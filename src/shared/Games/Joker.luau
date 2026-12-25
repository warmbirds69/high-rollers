--!strict
-- Don't Get the Joker: the rules, with no Roblox objects in them (unit-tested with Lune).
--
-- Everyone holds a few cards, and one of them is the Joker. On your turn you pull a card from
-- the next player, who may push one up to tempt you. A pair is laid down and pays points from
-- the mountain in the middle. The first players to run out of cards are paid for it. When only
-- the Joker is left, whoever holds it loses half their points. Once per round you can point at
-- who you think has it. Most points wins the House Prize; tied players play on, and after two
-- tiebreaks the Final Card decides (Games/FinalCard).
--
-- The points are only a score. Nobody pays in or stakes anything.

local Joker = {}

Joker.JOKER = 0 -- the other cards are a rank (1 to 4: J, Q, K, A) + 10 x a suit (0 to 3)
Joker.RANK_LETTERS = { "J", "Q", "K", "A" }
Joker.RANK_NAMES = { "Jacks", "Queens", "Kings", "Aces" }
Joker.PAIR = { 100, 200, 300, 400 }
Joker.OUT = 100 -- the last place that is paid for getting out; each one before it 100 more
Joker.CALL = 300 -- for pointing at the right player
Joker.MAX_HAND = 5 -- one of each rank and the Joker
Joker.MIN_PLAYERS = 3
Joker.MAX_PLAYERS = 9
Joker.PRIZE = 100 -- House Prize in Table Chips, put up by the house

-- Timing in seconds, shared so the server waits exactly as long as every screen plays.
Joker.OPEN_TIME = 6 -- the first deal: the match opens on the dealer
Joker.DEAL_TIME = 4.2
Joker.THINK_TIME = 10 -- to pull a card
Joker.SHOW_TIME = 1.6 -- a card moves over; always as long, so that it gives nothing away
Joker.PAIR_TIME = 2.1 -- a pair is laid down and paid
Joker.OUT_FROM = { pair = 1.7, card = 0.9 } -- when someone is paid for getting out
Joker.OUT_TIME = 1.1 -- longer then
Joker.TURN_TIME = 1.2 -- the last card lies in the middle and turns over
Joker.JOKER_TIME = 4.2
Joker.CALLS_FROM = 3.4 -- who spotted it, if anyone did
Joker.CALLS_TIME = 2.2 -- longer then

export type Rng = { NextNumber: (any) -> number }
export type Player = {
	score: number,
	live: boolean, -- plays this round (only the tied players do in a tiebreak)
	hand: { number },
	had: boolean, -- has held the Joker this round, so knows too much to point
	call: number?, -- who they pointed at
	out: number?, -- 1 for the first to run out of cards this round, 2 for the next
	bonus: number, -- for pointing right; a secret until the round is over
	got: number?, -- what the end of the round brought them
}
export type Match = {
	players: { Player },
	number: number, -- which round this is
	rounds: number,
	tied: { number }?, -- the players of a tiebreak round
	mountain: number, -- points still to be won
	full: number, -- and at the start of the round
	dealt: number, -- cards dealt this round
	turn: number, -- who pulls
	from: number, -- and from whom
	lift: number?, -- the card that player pushes up
	hover: number?, -- the card the other one is reaching for
	mixes: number, -- times someone shuffled, so that every screen can show it
}
export type Out = { who: number, place: number, won: number }
export type Pull = {
	to: number,
	from: number,
	slot: number, -- where the card was
	card: number,
	pair: { number }?, -- the two cards, when it made one
	won: number,
	outs: { Out }, -- who is paid for getting out
	over: boolean, -- only the Joker is left
}

function Joker.rankOf(card: number): number
	return card % 10
end

function Joker.suitOf(card: number): number
	return card // 10
end

function Joker.new(count: number): Match
	local players: { Player } = {}
	for i = 1, count do
		players[i] =
			{ score = 0, live = false, hand = {}, had = false, call = nil, out = nil, bonus = 0, got = nil }
	end
	return {
		players = players,
		number = 0,
		rounds = if count < 4 then 4 elseif count < 6 then 3 else 2,
		tied = nil,
		mountain = 0,
		full = 0,
		dealt = 0,
		turn = 1,
		from = 1,
		lift = nil,
		hover = nil,
		mixes = 0,
	}
end

-- The last round counts double. A tiebreak doesn't.
function Joker.isLast(match: Match): boolean
	return match.tied == nil and match.number == match.rounds
end

function Joker.pays(match: Match, rank: number): number
	return Joker.PAIR[rank] * (if Joker.isLast(match) then 2 else 1)
end

local function shuffle(list: { number }, rng: Rng)
	for i = #list, 2, -1 do
		local j = 1 + math.floor(rng:NextNumber() * i)
		list[i], list[j] = list[j], list[i]
	end
end

function Joker.live(match: Match): { number }
	local list = {}
	for i, p in match.players do
		if p.live then
			table.insert(list, i)
		end
	end
	return list
end

-- What getting out as number `place` pays. The fewer play, the fewer places are paid and the
-- less they pay, or whoever is out first would win too often: 100 with three players, 200 and
-- 100 with four or five, 300, 200 and 100 with more. Double in the last round.
function Joker.outPays(match: Match, place: number): number
	local count = #Joker.live(match)
	local places = if count < 4 then 1 elseif count < 6 then 2 else 3
	return math.max(places - place + 1, 0) * Joker.OUT * (if Joker.isLast(match) then 2 else 1)
end

function Joker.left(match: Match): number
	local count = 0
	for _, p in match.players do
		count += #p.hand
	end
	return count
end

function Joker.holder(match: Match): number
	for i, p in match.players do
		if table.find(p.hand, Joker.JOKER) then
			return i
		end
	end
	return 0
end

-- The next player round the table after `index` who has cards.
local function nextWithCards(match: Match, index: number): number
	local count = #match.players
	for step = 1, count do
		local i = (index + step - 1) % count + 1
		if #match.players[i].hand > 0 then
			return i
		end
	end
	return index
end

-- Three different cards each, so nobody starts with a pair, an even number of every rank, and
-- one Joker. With an odd number of players whoever gets the Joker has one other card less.
function Joker.deal(match: Match, rng: Rng)
	match.number += 1
	for i, p in match.players do
		p.live = match.tied == nil or table.find(match.tied, i) ~= nil
		p.hand, p.had, p.call, p.out, p.bonus, p.got = {}, false, nil, nil, 0, nil
	end
	local live = Joker.live(match)
	local at = 1 + math.floor(rng:NextNumber() * #live)
	local counts: { number }
	repeat
		counts = { 0, 0, 0, 0 }
		for k, i in live do
			local ranks = { 1, 2, 3, 4 }
			shuffle(ranks, rng)
			local hand: { number } = {}
			for n = 1, if #live % 2 == 1 and k == at then 2 else 3 do
				hand[n] = ranks[n]
				counts[ranks[n]] += 1
			end
			match.players[i].hand = hand
		end
		local even = true
		for _, count in counts do
			even = even and count % 2 == 0
		end
	until even
	match.mountain = 0
	for rank, count in counts do
		match.mountain += Joker.pays(match, rank) * count / 2
	end
	match.full = match.mountain
	-- The suits are only for looks.
	local seen = { 0, 0, 0, 0 }
	for k, i in live do
		local p = match.players[i]
		for n, rank in p.hand do
			p.hand[n] = rank + 10 * (seen[rank] % 4)
			seen[rank] += 1
		end
		if k == at then
			table.insert(p.hand, Joker.JOKER)
			p.had = true
		end
		shuffle(p.hand, rng)
	end
	match.dealt = Joker.left(match)
	match.lift, match.hover = nil, nil
	match.turn = live[1 + math.floor(rng:NextNumber() * #live)]
	match.from = nextWithCards(match, match.turn)
end

-- Whoever is being pulled from pushes a card up, or back down.
function Joker.lift(match: Match, index: number, slot: number): boolean
	if index ~= match.from or not match.players[index].hand[slot] then
		return false
	end
	match.lift = if match.lift == slot then nil else slot
	return true
end

-- Whoever is being pulled from shuffles their hand.
function Joker.mix(match: Match, index: number, rng: Rng): boolean
	if index ~= match.from then
		return false
	end
	shuffle(match.players[index].hand, rng)
	match.lift, match.hover = nil, nil
	match.mixes += 1
	return true
end

-- Whoever pulls reaches for a card without taking it.
function Joker.reach(match: Match, index: number, slot: number): boolean
	if index ~= match.turn or not match.players[match.from].hand[slot] then
		return false
	end
	match.hover = slot
	return true
end

-- Pays the players of this turn who have no cards left. Whoever pulled goes first.
local function payOuts(match: Match, turn: { number }): { Out }
	local place = 1
	for _, p in match.players do
		place += if p.out then 1 else 0
	end
	local outs: { Out } = {}
	for _, i in turn do
		local p = match.players[i]
		if #p.hand == 0 then
			p.out = place
			local won = Joker.outPays(match, place)
			if won > 0 then
				p.score += won
				table.insert(outs, { who = i, place = place, won = won })
			end
			place += 1
		end
	end
	return outs
end

-- The player whose turn it is takes a card, and the turn passes on.
function Joker.pull(match: Match, slot: number, rng: Rng): Pull
	local to, from = match.turn, match.from
	local own, other = match.players[to], match.players[from]
	local card = table.remove(other.hand, slot) :: number
	local pair, won = nil, 0
	if card == Joker.JOKER then
		own.had = true
	else
		for k, held in own.hand do
			if held ~= Joker.JOKER and Joker.rankOf(held) == Joker.rankOf(card) then
				table.remove(own.hand, k)
				pair = { card, held }
				won = Joker.pays(match, Joker.rankOf(card))
				own.score += won
				match.mountain -= won
				break
			end
		end
	end
	if not pair then
		table.insert(own.hand, 1 + math.floor(rng:NextNumber() * (#own.hand + 1)), card)
	end
	match.lift, match.hover = nil, nil
	local outs = payOuts(match, { to, from })
	local over = Joker.left(match) == 1
	if not over then
		match.turn = if #other.hand > 0 then from else nextWithCards(match, from)
		match.from = nextWithCards(match, match.turn)
	end
	return {
		to = to,
		from = from,
		slot = slot,
		card = card,
		pair = pair,
		won = won,
		outs = outs,
		over = over,
	}
end

-- Pointing is only worth something while plenty of cards are left.
function Joker.isOpen(match: Match): boolean
	return Joker.left(match) > match.dealt / 2
end

function Joker.mayCall(match: Match, index: number): boolean
	local p = match.players[index]
	return p.live and p.call == nil and not p.had and Joker.isOpen(match)
end

-- Player `index` points at who they think has the Joker.
function Joker.call(match: Match, index: number, who: number): boolean
	local other = match.players[who]
	if index == who or not other or #other.hand == 0 or not Joker.mayCall(match, index) then
		return false
	end
	match.players[index].call = who
	match.players[index].bonus = if Joker.holder(match) == who then Joker.CALL else 0
	return true
end

-- Only the Joker is left. Returns who is stuck with it, what they lose, and who had pointed at
-- the player who had it at the time.
function Joker.settle(match: Match): (number, number, { number })
	local stuck = Joker.holder(match)
	local p = match.players[stuck]
	local lost = math.ceil(p.score / 20) * 10
	local right = {}
	for i, q in match.players do
		local got = q.bonus - (if i == stuck then lost else 0)
		q.got = got
		q.score += got
		if q.bonus > 0 then
			table.insert(right, i)
		end
	end
	return stuck, lost, right
end

-- Between rounds: the winner, or nil when there is another round to play (a tiebreak if
-- match.tied is set).
function Joker.winner(match: Match): number?
	if not match.tied and match.number < match.rounds then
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

---------------------------------------------------------------- AI players

-- `nerve` is how daring an AI player is, about 0.7 to 1.5.
local function share(nerve: number, low: number, high: number): number
	return low + math.clamp((nerve - 0.7) / 0.8, 0, 1) * (high - low)
end

local function anySlot(count: number, rng: Rng): number
	return 1 + math.floor(rng:NextNumber() * count)
end

-- The card an AI player pushes up at whoever pulls from them, if any. The daring ones push
-- the Joker itself more often.
function Joker.botLift(match: Match, nerve: number, rng: Rng): number?
	local hand = match.players[match.from].hand
	local joker = table.find(hand, Joker.JOKER)
	if joker and rng:NextNumber() < share(nerve, 0.25, 0.8) then
		return joker
	end
	return if rng:NextNumber() < 0.55 then anySlot(#hand, rng) else nil
end

-- The card an AI player takes: the one pushed at them, or most often any other.
function Joker.botPull(match: Match, nerve: number, rng: Rng): number
	local count = #match.players[match.from].hand
	local lift = match.lift
	if not lift or count == 1 then
		return anySlot(count, rng)
	elseif rng:NextNumber() < share(nerve, 0.15, 0.55) then
		return lift
	end
	return (lift - 1 + anySlot(count - 1, rng)) % count + 1
end

return Joker
