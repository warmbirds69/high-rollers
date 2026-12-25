--!strict
-- The Final Card: how a table game ends when its tiebreakers end in a tie too. The rules, with
-- no Roblox objects in them (unit-tested with Lune).
--
-- Tied players get TIEBREAKS extra rounds of the game itself. If some are still tied after
-- that, the dealer lays out a few cards face down, all with different numbers. Each of them
-- grabs one, and what is taken is taken. Then the grabbed cards are turned over one by one and
-- the highest number wins, so this can't end in a tie.

local FinalCard = {}

FinalCard.TIEBREAKS = 2 -- extra rounds of the game before it comes to this
FinalCard.TOP = 12 -- the numbers on the cards: 1 to this
FinalCard.MIN_CARDS = 5
FinalCard.SPARE = 2 -- more cards than players, so the last one still has a choice

-- Timing in seconds, shared so the server waits exactly as long as every screen plays.
FinalCard.DEAL_TIME = 3.4
FinalCard.DEAL_FROM = 1.2 -- the first card leaves the dealer
FinalCard.DEAL_LAST = 1.6 -- time for all the cards
FinalCard.THINK_TIME = 8 -- to grab one; then the dealer picks for you
FinalCard.FIRST_FLIP = 1.1 -- the cards nobody took are swept away first
FinalCard.FLIP_STEP = 0.9
FinalCard.LAST_STEP = 1.9 -- before each of the last two
FinalCard.FLIP = 0.35 -- a card turns over
FinalCard.AFTER_TIME = 1.6 -- after the last one

export type Rng = { NextNumber: (any) -> number }
export type Final = {
	who: { number }, -- the tied players
	cards: { number }, -- what is on each card; a secret until everyone has one
	owners: { number }, -- who has each card; 0 = nobody
}

-- Whether the Final Card decides it, when players are tied after `played` tiebreakers.
function FinalCard.isDue(played: number): boolean
	return played >= FinalCard.TIEBREAKS
end

local function shuffle(list: { number }, rng: Rng)
	for i = #list, 2, -1 do
		local j = 1 + math.floor(rng:NextNumber() * i)
		list[i], list[j] = list[j], list[i]
	end
end

function FinalCard.new(who: { number }, rng: Rng): Final
	local numbers = {}
	for value = 1, FinalCard.TOP do
		numbers[value] = value
	end
	shuffle(numbers, rng)
	local count = math.min(math.max(#who + FinalCard.SPARE, FinalCard.MIN_CARDS), FinalCard.TOP)
	return {
		who = table.clone(who),
		cards = table.move(numbers, 1, count, 1, {}),
		owners = table.create(count, 0),
	}
end

-- The card player `index` has; nil if they have none.
function FinalCard.cardOf(final: Final, index: number): number?
	return table.find(final.owners, index)
end

-- Player `index` grabs a card. False when they aren't in this, have one, or it is taken.
function FinalCard.grab(final: Final, index: number, card: number): boolean
	if final.owners[card] ~= 0 or not table.find(final.who, index) or FinalCard.cardOf(final, index) then
		return false
	end
	final.owners[card] = index
	return true
end

-- One of the cards that are left.
function FinalCard.anyCard(final: Final, rng: Rng): number
	local free = {}
	for card, owner in final.owners do
		if owner == 0 then
			table.insert(free, card)
		end
	end
	return free[1 + math.floor(rng:NextNumber() * #free)]
end

-- Everyone has a card: the order they are turned over in, and who wins. The two highest come
-- last, either of them first, so it is open until the very last card.
function FinalCard.settle(final: Final, rng: Rng): ({ number }, number)
	local order: { number } = {}
	for card, owner in final.owners do
		if owner ~= 0 then
			table.insert(order, card)
		end
	end
	table.sort(order, function(a, b)
		return final.cards[a] > final.cards[b]
	end)
	local winner = final.owners[order[1]]
	local last = { order[1], order[2] }
	local rest = table.move(order, 3, #order, 1, {})
	shuffle(rest, rng)
	shuffle(last, rng)
	return table.move(last, 1, #last, #rest + 1, rest), winner
end

-- When each of `count` cards starts to turn, in seconds from the start of the reveal, and how
-- long the whole reveal takes.
function FinalCard.beats(count: number): ({ number }, number)
	local beats = {}
	local t = FinalCard.FIRST_FLIP
	for k = 1, count do
		if k > 1 or count <= 2 then
			t += if k > count - 2 then FinalCard.LAST_STEP else FinalCard.FLIP_STEP
		end
		beats[k] = t
	end
	return beats, t + FinalCard.FLIP + FinalCard.AFTER_TIME
end

return FinalCard
