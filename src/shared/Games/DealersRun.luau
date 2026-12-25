--!strict
-- Dealer's Run: the rules, with no Roblox objects in them (unit-tested with Lune).
--
-- The dealer turns number cards over one at a time, and each one adds points to a pile in
-- the middle. After every card everyone still in secretly picks Stay or Leave, and all the
-- picks are shown at once. Whoever leaves splits the pile between them, so leaving alone
-- takes all of it. A number that is already on the table ends the run, and everyone still in
-- gets nothing from it. Most points after five runs wins the House Prize; tied players
-- play on, and after two tiebreaks the Final Card decides (Games/FinalCard).
--
-- The points are only a score. Nobody pays in or stakes anything.

local DealersRun = {}

DealersRun.TOP = 12 -- the deck: COPIES each of 1 to TOP, shuffled again for every run
DealersRun.COPIES = 2
DealersRun.ROUNDS = 5
DealersRun.POINTS = 10 -- a card pays its number x how many cards are out x this
DealersRun.MIN_PLAYERS = 3
DealersRun.MAX_PLAYERS = 9
DealersRun.PRIZE = 100 -- House Prize in Table Chips, put up by the house

-- Timing in seconds, shared so the server waits exactly as long as every screen plays.
DealersRun.SHUFFLE_TIME = 3
DealersRun.THINK_TIME = 10 -- to pick Stay or Leave
DealersRun.LOCKED_TIME = 0.5 -- between the last pick and the reveal
DealersRun.SHOW_TIME = 2.6 -- the picks are turned over and the pile is split
DealersRun.LAND = 0.75 -- a card leaves the dealer and lies face down
DealersRun.READ_TIME = 1.1 -- to see what a card was worth
DealersRun.CAUGHT_TIME = 3.6 -- to take in a repeat
DealersRun.SAFE_TIME = 2.6 -- everyone got out

export type Rng = { NextNumber: (any) -> number }
export type Player = {
	score: number,
	live: boolean, -- still in this run
	got: number, -- what they left this run with
	caught: boolean, -- still in when this run ended
	pick: boolean?, -- true = leave; nil = not picked yet
}
export type Run = {
	players: { Player },
	number: number, -- which run this is
	tied: { number }?, -- the players of a tiebreak run
	deck: { number },
	out: { number }, -- cards on the table, in order
	pile: number,
}
export type Flip = {
	card: number,
	worth: number, -- 0 for a repeat
	hit: number?, -- the card on the table it repeats: the run is over
	lost: number, -- points that went with it
}
export type Split = { left: { number }, each: number }

function DealersRun.new(count: number): Run
	local players: { Player } = {}
	for i = 1, count do
		players[i] = { score = 0, live = false, got = 0, caught = false, pick = nil }
	end
	return { players = players, number = 0, tied = nil, deck = {}, out = {}, pile = 0 }
end

-- The last run counts double. A tiebreak doesn't.
function DealersRun.isLast(run: Run): boolean
	return run.tied == nil and run.number == DealersRun.ROUNDS
end

-- Starts the next run: a full, shuffled deck and everyone back in (or just the tied players).
function DealersRun.deal(run: Run, rng: Rng)
	run.number += 1
	run.deck, run.out, run.pile = {}, {}, 0
	for value = 1, DealersRun.TOP do
		for _ = 1, DealersRun.COPIES do
			table.insert(run.deck, value)
		end
	end
	for i = #run.deck, 2, -1 do
		local j = 1 + math.floor(rng:NextNumber() * i)
		run.deck[i], run.deck[j] = run.deck[j], run.deck[i]
	end
	for i, p in run.players do
		p.live = run.tied == nil or table.find(run.tied, i) ~= nil
		p.got, p.caught, p.pick = 0, false, nil
	end
end

function DealersRun.live(run: Run): { number }
	local list = {}
	for i, p in run.players do
		if p.live then
			table.insert(list, i)
		end
	end
	return list
end

-- How many of the cards left would end the run.
function DealersRun.bad(run: Run): number
	local count = 0
	for _, value in run.deck do
		if table.find(run.out, value) then
			count += 1
		end
	end
	return count
end

-- The chance that the next card ends the run. The first two are always different.
function DealersRun.risk(run: Run): number
	if #run.out < 2 then
		return 0
	end
	return DealersRun.bad(run) / math.max(1, #run.deck)
end

-- What each point on the next card would pay.
function DealersRun.times(run: Run): number
	return DealersRun.POINTS * (#run.out + 1) * (if DealersRun.isLast(run) then 2 else 1)
end

-- Turns the next card over.
function DealersRun.flip(run: Run): Flip
	local at = #run.deck
	if #run.out < 2 then
		while table.find(run.out, run.deck[at]) do
			at -= 1
		end
	end
	local times = DealersRun.times(run)
	local card = table.remove(run.deck, at) :: number
	local hit = table.find(run.out, card)
	table.insert(run.out, card)
	if hit then
		local lost = run.pile
		run.pile = 0
		for _, p in run.players do
			if p.live then
				p.live, p.caught = false, true
			end
		end
		return { card = card, worth = 0, hit = hit, lost = lost }
	end
	local worth = card * times
	run.pile += worth
	return { card = card, worth = worth, hit = nil, lost = 0 }
end

-- Player `index` picks Leave (true) or Stay. False when they can't, or already did.
function DealersRun.choose(run: Run, index: number, leave: boolean): boolean
	local p = run.players[index]
	if not p or not p.live or p.pick ~= nil then
		return false
	end
	p.pick = leave
	return true
end

-- Everyone who picked Leave splits the pile; points that don't divide stay on the table.
-- Whoever didn't pick stays.
function DealersRun.settle(run: Run): Split
	local left = {}
	for i, p in run.players do
		if p.live and p.pick then
			table.insert(left, i)
		end
		p.pick = nil
	end
	local each = if #left > 0 then run.pile // #left else 0
	for _, i in left do
		local p = run.players[i]
		p.live = false
		p.got = each
		p.score += each
	end
	run.pile -= each * #left
	return { left = left, each = each }
end

-- Between runs: the winner, or nil when there is another run to play (a tiebreak if
-- run.tied is set).
function DealersRun.winner(run: Run): number?
	if not run.tied and run.number < DealersRun.ROUNDS then
		return nil
	end
	local among: { number } = run.tied or {}
	if not run.tied then
		for i in run.players do
			table.insert(among, i)
		end
	end
	local best, top = -1, {}
	for _, i in among do
		local score = run.players[i].score
		if score > best then
			best, top = score, { i }
		elseif score == best then
			table.insert(top, i)
		end
	end
	if #top == 1 then
		return top[1]
	end
	run.tied = top
	return nil
end

-- How long a card is held back before it is turned, from 0 (no hurry) to 1.
function DealersRun.tension(risk: number): number
	return math.clamp(risk * 2.6, 0, 1)
end

-- Seconds from the start of a flip until the card starts to turn, and until it is face up.
function DealersRun.turnTimes(risk: number): (number, number)
	local tension = DealersRun.tension(risk)
	local from = DealersRun.LAND + tension * 1.25
	return from, from + 0.22 + tension * 0.35
end

---------------------------------------------------------------- AI players

-- Tuned by playing thousands of games: no fixed habit ("always leave at three cards")
-- beats these AI players at any table size.
local NEXT, PILE, CROWD = 1.21, 0.77, 0.73

-- The chance that AI player `index` leaves now. `nerve`: how long they tend to hang on, about 0.7 to 1.5.
function DealersRun.leaveChance(run: Run, index: number, nerve: number): number
	local live = #DealersRun.live(run)
	local lead = 0
	for _, p in run.players do
		lead = math.max(lead, p.score)
	end
	local behind = if lead > 0 then (lead - run.players[index].score) / lead else 0
	-- What staying is worth: the next cards, shared with the others, if the run survives.
	local stay = (1 - DealersRun.risk(run))
		* (NEXT * 6.5 * DealersRun.times(run) + PILE * run.pile)
		/ live ^ CROWD
		* math.sqrt(nerve)
		* (1 + behind * 0.25 * math.min(run.number / DealersRun.ROUNDS, 1))
	if stay <= 0 then
		return 0.85
	end
	if live < 2 then
		return if run.pile > stay then 0.85 else 0.08
	end
	-- Just often enough that sneaking out early isn't free: the more the pile beats staying,
	-- the more of them go.
	return math.clamp((run.pile / stay - 1) / (live - 1), 0.03, 0.85)
end

return DealersRun
