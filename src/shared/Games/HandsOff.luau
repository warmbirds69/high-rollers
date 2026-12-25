--!strict
-- Hands Off: the rules, with no Roblox objects in them (unit-tested with Lune).
--
-- A few piles lie on the table, small to big. Everyone secretly grabs one, and all the hands
-- come down at once. Alone on a pile, you take it. Two or more on the same pile and nobody
-- gets it. Every pile left on the table grows, the last round counts double, and most points
-- after eight rounds wins the House Prize; tied players
-- play on, and after two tiebreaks the Final Card decides (Games/FinalCard).
--
-- The points are only a score. Nobody pays in or stakes anything.

local HandsOff = {}

HandsOff.ROUNDS = 8
HandsOff.MIN_PLAYERS = 3
HandsOff.MAX_PLAYERS = 9
HandsOff.MAX_PILES = 5
HandsOff.PRIZE = 100 -- House Prize in Table Chips, put up by the house

-- Timing in seconds, shared so the server waits exactly as long as every screen plays.
HandsOff.OPEN_TIME = 4.6 -- the first deal: the match opens on the dealer
HandsOff.DEAL_TIME = 2.2 -- the piles grow
HandsOff.THINK_TIME = 10 -- to pick a pile
HandsOff.LOCKED_TIME = 0.5 -- between the last pick and the reveal
HandsOff.FLY = 0.35 -- the hands leave the players' places
HandsOff.LANDED = 1.15 -- and lie face up at their piles
HandsOff.FIRST_PILE = 1.9 -- the smallest pile is settled
HandsOff.TAKEN_TIME = 1.2 -- for a pile that goes to someone
HandsOff.CLASH_TIME = 1.4 -- for one nobody gets
HandsOff.BIG = 500 -- a pile this big gets a little longer
HandsOff.BIG_TIME = 0.35
HandsOff.AFTER_TIME = 0.6 -- after the last one

export type Rng = { NextNumber: (any) -> number }
export type Player = {
	score: number,
	live: boolean, -- plays this round (only the tied players do in a tiebreak)
	got: number, -- what they took this round
	pick: number?, -- a pile; nil = not picked yet
}
export type Match = {
	players: { Player },
	number: number, -- which round this is
	tied: { number }?, -- the players of a tiebreak round
	base: { number }, -- what each pile starts at, and grows by every round
	piles: { number },
}
export type Outcome = { value: number, who: { number } } -- of one pile

-- Fewer piles than players, so somebody always gets in somebody's way.
function HandsOff.base(count: number): { number }
	if count < 4 then
		return { 100, 200, 300 }
	elseif count < 6 then
		return { 100, 150, 200, 300 }
	end
	return { 50, 100, 150, 200, 300 }
end

function HandsOff.new(count: number): Match
	local players: { Player } = {}
	for i = 1, count do
		players[i] = { score = 0, live = false, got = 0, pick = nil }
	end
	local base = HandsOff.base(count)
	return { players = players, number = 0, tied = nil, base = base, piles = table.create(#base, 0) }
end

-- The last round counts double. A tiebreak doesn't.
function HandsOff.isLast(match: Match): boolean
	return match.tied == nil and match.number == HandsOff.ROUNDS
end

-- Starts the next round: every pile grows by what it started at.
function HandsOff.deal(match: Match)
	match.number += 1
	local times = if HandsOff.isLast(match) then 2 else 1
	for i, base in match.base do
		match.piles[i] = (match.piles[i] + base) * times
	end
	for i, p in match.players do
		p.live = match.tied == nil or table.find(match.tied, i) ~= nil
		p.got, p.pick = 0, nil
	end
end

function HandsOff.live(match: Match): { number }
	local list = {}
	for i, p in match.players do
		if p.live then
			table.insert(list, i)
		end
	end
	return list
end

-- Player `index` picks a pile. False when they can't, or already did.
function HandsOff.choose(match: Match, index: number, pile: number): boolean
	local p = match.players[index]
	if not p or not p.live or p.pick ~= nil or not match.piles[pile] then
		return false
	end
	p.pick = pile
	return true
end

-- Whoever is alone on a pile takes it. Everyone still in must have picked.
function HandsOff.settle(match: Match): { Outcome }
	local outcomes: { Outcome } = {}
	for pile, value in match.piles do
		local who = {}
		for i, p in match.players do
			if p.live and p.pick == pile then
				table.insert(who, i)
			end
		end
		if #who == 1 then
			local p = match.players[who[1]]
			p.got = value
			p.score += value
			match.piles[pile] = 0
		end
		outcomes[pile] = { value = value, who = who }
	end
	return outcomes
end

-- When each pile is settled, small to big, in seconds from the start of the reveal, and how
-- long the whole reveal takes. Piles nobody picked are skipped.
function HandsOff.beats(outcomes: { Outcome }): ({ { pile: number, at: number } }, number)
	local beats = {}
	local t = HandsOff.FIRST_PILE
	for pile, outcome in outcomes do
		if #outcome.who > 0 then
			table.insert(beats, { pile = pile, at = t })
			t += (if #outcome.who == 1 then HandsOff.TAKEN_TIME else HandsOff.CLASH_TIME)
			t += (if outcome.value >= HandsOff.BIG then HandsOff.BIG_TIME else 0)
		end
	end
	return beats, t + HandsOff.AFTER_TIME
end

-- Between rounds: the winner, or nil when there is another round to play (a tiebreak if
-- match.tied is set).
function HandsOff.winner(match: Match): number?
	if not match.tied and match.number < HandsOff.ROUNDS then
		return nil
	end
	local among: { number } = match.tied or {}
	if not match.tied then
		for i in match.players do
			table.insert(among, i)
		end
	end
	local best, top = -1, {}
	for _, i in among do
		local score = match.players[i].score
		if score > best then
			best, top = score, { i }
		elseif score == best then
			table.insert(top, i)
		end
	end
	if #top == 1 then
		return top[1]
	end
	match.tied = top
	return nil
end

---------------------------------------------------------------- AI players

-- How much AI players lean towards the big piles, for a small, middle and big table. Tuned by
-- playing thousands of games, so that no fixed habit ("always the second biggest") wins.
local GREED_SMALL, GREED_MIDDLE, GREED_BIG = 0.45, 0.25, 0.05

-- How often to pick each pile when `count` people choose at once and nobody can do better by
-- favouring one: the bigger the pile, the more likely someone else is on it.
function HandsOff.odds(piles: { number }, count: number): { number }
	local others = math.max(1, count - 1)
	local low, high = 0, 0
	for _, value in piles do
		high = math.max(high, value)
	end
	-- `worth`: what every pile that gets picked is worth on average.
	local function at(worth: number): ({ number }, number)
		local odds, sum = {}, 0
		for i, value in piles do
			odds[i] = if value > worth then 1 - (worth / value) ^ (1 / others) else 0
			sum += odds[i]
		end
		return odds, sum
	end
	for _ = 1, 40 do
		local middle = (low + high) / 2
		local _, sum = at(middle)
		if sum > 1 then
			low = middle
		else
			high = middle
		end
	end
	return (at(high))
end

-- The pile AI player `index` goes for. `nerve`: how much they like the big ones, about 0.7
-- to 1.5. Whoever is behind goes for more.
function HandsOff.botPick(match: Match, index: number, nerve: number, rng: Rng): number
	local live = HandsOff.live(match)
	local lead, biggest = 0, 1
	for _, i in live do
		lead = math.max(lead, match.players[i].score)
	end
	for _, value in match.piles do
		biggest = math.max(biggest, value)
	end
	local behind = if lead > 0 then (lead - match.players[index].score) / lead else 0
	local greed = (if #live < 4 then GREED_SMALL elseif #live < 6 then GREED_MIDDLE else GREED_BIG)
		+ math.log(nerve) * 0.6
		+ behind * 0.3 * match.number / HandsOff.ROUNDS
	local weights, sum = {}, 0
	for i, odds in HandsOff.odds(match.piles, #live) do
		weights[i] = (odds + 0.01) * (match.piles[i] / biggest) ^ greed
		sum += weights[i]
	end
	local roll = rng:NextNumber() * sum
	for i, weight in weights do
		roll -= weight
		if roll < 0 then
			return i
		end
	end
	return #weights
end

return HandsOff
