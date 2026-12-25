--!strict
-- Meltdown: the rules, with no Roblox objects in them (unit-tested with Lune).
--
-- A spark runs round the reactor and stops on one of its slices. A slice that is still cool
-- melts, and the pile of chips grows. Then everyone still in secretly picks Stay or Leave, and
-- all the picks are shown at once. Whoever leaves takes an equal share of the pile, and one
-- more slice melts behind each of them. When the spark stops on a melted slice the reactor
-- melts down, and everyone still in gets nothing. Most points after five rounds wins the House
-- Prize; tied players play on, and after two tiebreaks the Final Card decides
-- (Games/FinalCard).
--
-- The points are only a score. Nobody pays in or stakes anything.

local Meltdown = {}

Meltdown.ROUNDS = 5
Meltdown.MIN_PLAYERS = 3
Meltdown.MAX_PLAYERS = 9
Meltdown.SLICES = 12
Meltdown.SLICES_BIG = 16 -- with 6 or more players, who melt more of them by leaving
Meltdown.POINTS = 100 -- spin number x players x this goes on the pile
Meltdown.STEP = 10 -- shares are whole tens
Meltdown.PRIZE = 100 -- House Prize in Table Chips, put up by the house

-- Timing in seconds, shared so the server waits exactly as long as every screen plays.
Meltdown.OPEN_TIME = 4.2 -- the first round: the match opens on the dealer
Meltdown.DEAL_TIME = 2.2 -- the reactor cools down for a new round
Meltdown.THINK_TIME = 10 -- to pick Stay or Leave
Meltdown.LOCKED_TIME = 0.5 -- between the last pick and the reveal
Meltdown.READ_TIME = 1.5 -- after a safe spin
Meltdown.MELT_TIME = 3.6 -- to take in a meltdown
Meltdown.SHOWN = 0.8 -- the picks are face up and the leavers are paid
Meltdown.MELT_FROM = 1.5 -- the first slice melts behind them
Meltdown.MELT_STEP = 0.18
Meltdown.SHOW_TIME = 2.4 -- plus a MELT_STEP for every slice
Meltdown.CLEAR_TIME = 1.2 -- everyone got out

export type Rng = { NextNumber: (any) -> number }
export type Player = {
	score: number,
	live: boolean, -- still in this round
	got: number, -- what they left this round with
	caught: boolean, -- still in at the meltdown
	pick: boolean?, -- true = leave; nil = not picked yet
}
export type Match = {
	players: { Player },
	number: number, -- which round this is
	tied: { number }?, -- the players of a tiebreak round
	slices: number,
	hot: { number }, -- the melted ones, in the order they melted
	spins: number, -- safe ones this round
	pile: number,
}
export type Spin = {
	slice: number, -- where the spark stops
	off: number, -- how far from that slice's middle, -1 to 1 half slices
	hit: boolean, -- it was melted: the round is over
	added: number,
	lost: number,
}
export type Split = { left: { number }, each: number, melted: { number } }

function Meltdown.new(count: number): Match
	local players: { Player } = {}
	for i = 1, count do
		players[i] = { score = 0, live = false, got = 0, caught = false, pick = nil }
	end
	return {
		players = players,
		number = 0,
		tied = nil,
		slices = if count > 5 then Meltdown.SLICES_BIG else Meltdown.SLICES,
		hot = {},
		spins = 0,
		pile = 0,
	}
end

-- The last round counts double. A tiebreak doesn't.
function Meltdown.isLast(match: Match): boolean
	return match.tied == nil and match.number == Meltdown.ROUNDS
end

local function anySlice(match: Match, rng: Rng): number
	return 1 + math.floor(rng:NextNumber() * match.slices)
end

-- Starts the next round: a cool reactor with one melted slice, and everyone back in (or just
-- the tied players).
function Meltdown.deal(match: Match, rng: Rng)
	match.number += 1
	match.hot = { anySlice(match, rng) }
	match.spins, match.pile = 0, 0
	for i, p in match.players do
		p.live = match.tied == nil or table.find(match.tied, i) ~= nil
		p.got, p.caught, p.pick = 0, false, nil
	end
end

function Meltdown.live(match: Match): { number }
	local list = {}
	for i, p in match.players do
		if p.live then
			table.insert(list, i)
		end
	end
	return list
end

-- The chance that the next spin is a meltdown. The first one of a round is always safe.
function Meltdown.risk(match: Match): number
	return if match.spins == 0 then 0 else #match.hot / match.slices
end

-- What the next safe spin puts on the pile.
function Meltdown.adds(match: Match): number
	return (match.spins + 1) * #match.players * Meltdown.POINTS * (if Meltdown.isLast(match) then 2 else 1)
end

-- What everyone still in would leave with now.
function Meltdown.share(match: Match): number
	return match.pile // math.max(1, #Meltdown.live(match)) // Meltdown.STEP * Meltdown.STEP
end

function Meltdown.spin(match: Match, rng: Rng): Spin
	local slice = anySlice(match, rng)
	while match.spins == 0 and table.find(match.hot, slice) do
		slice = anySlice(match, rng)
	end
	local off = (rng:NextNumber() - 0.5) * 1.1
	if table.find(match.hot, slice) then
		local lost = match.pile
		match.pile = 0
		for _, p in match.players do
			if p.live then
				p.live, p.caught = false, true
			end
		end
		return { slice = slice, off = off, hit = true, added = 0, lost = lost }
	end
	local added = Meltdown.adds(match)
	match.pile += added
	match.spins += 1
	table.insert(match.hot, slice)
	return { slice = slice, off = off, hit = false, added = added, lost = 0 }
end

-- Player `index` picks Leave (true) or Stay. False when they can't, or already did.
function Meltdown.choose(match: Match, index: number, leave: boolean): boolean
	local p = match.players[index]
	if not p or not p.live or p.pick ~= nil then
		return false
	end
	p.pick = leave
	return true
end

-- Everyone who picked Leave takes a share, and a slice melts behind each of them, but never
-- the last cool one. Whoever didn't pick stays.
function Meltdown.settle(match: Match, rng: Rng): Split
	local each = Meltdown.share(match)
	local left, melted = {}, {}
	for i, p in match.players do
		if p.live and p.pick then
			table.insert(left, i)
		end
		p.pick = nil
	end
	for _, i in left do
		local p = match.players[i]
		p.live = false
		p.got = each
		p.score += each
		match.pile -= each
		if #match.hot < match.slices - 1 then
			local slice = anySlice(match, rng)
			while table.find(match.hot, slice) do
				slice = slice % match.slices + 1
			end
			table.insert(match.hot, slice)
			table.insert(melted, slice)
		end
	end
	return { left = left, each = each, melted = melted }
end

-- Between rounds: the winner, or nil when there is another round to play (a tiebreak if
-- match.tied is set).
function Meltdown.winner(match: Match): number?
	if not match.tied and match.number < Meltdown.ROUNDS then
		return nil
	end
	local best, top = -1, {}
	for i, p in match.players do
		if match.tied and not table.find(match.tied, i) then
			continue
		elseif p.score > best then
			best, top = p.score, { i }
		elseif p.score == best then
			table.insert(top, i)
		end
	end
	if #top == 1 then
		return top[1]
	end
	match.tied = top
	return nil
end

-- How long the spark runs before it stops: longer the more has melted.
function Meltdown.spinTime(risk: number): number
	return if risk == 0 then 2.2 else 3.2 + math.min(1.4, risk * 2)
end

---------------------------------------------------------------- AI players

-- How much AI players trust one more spin, for a small and a big table. Tuned by playing
-- thousands of games, so that no fixed habit ("always leave after two spins") wins.
local TRUST, TRUST_BIG = 0.95, 0.85

-- The chance that AI player `index` leaves now: what they have in hand against what one more
-- spin is worth, with others leaving too and melting slices as they go. `nerve`: how long they
-- tend to hang on, about 0.7 to 1.5.
function Meltdown.leaveChance(match: Match, index: number, nerve: number): number
	local live, share = #Meltdown.live(match), Meltdown.share(match)
	local lead = 0
	for _, p in match.players do
		lead = math.max(lead, p.score)
	end
	local behind = if lead > 0 then (lead - match.players[index].score) / lead else 0
	local trust = (if #match.players > 5 then TRUST_BIG else TRUST)
		* math.sqrt(nerve)
		* (1 + behind * 0.2 * math.min(match.number / Meltdown.ROUNDS, 1))
	-- How likely everyone is to leave depends on how likely everyone else is.
	local chance = 0.3
	for _ = 1, 6 do
		local risk = math.min(0.95, (#match.hot + chance * (live - 1)) / match.slices)
		local stay = (1 - risk) * (share + Meltdown.adds(match) / math.max(1, live * (1 - chance))) * trust
		chance = chance / 2 + 0.5 / (1 + math.exp((stay - share) / (share * 0.12 + 25)))
	end
	return chance
end

return Meltdown
