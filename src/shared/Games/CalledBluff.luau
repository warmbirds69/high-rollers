--!strict
-- Called Bluff: the rules, as pure functions shared by the server and the tests.
--
-- Everyone holds a hidden hand. Players take turns making a claim about ALL hands at
-- the table combined ("at least 4 Crowns"). On your turn you either RAISE (a bigger
-- claim) or CALL BLUFF on the last claim. Then every hand is shown: if the claim was
-- true the caller loses a life chip, otherwise the claimer does. Wild cards count as
-- every suit. Lost life chips go to the dealer (never to another player). Each new
-- round deals as many cards as you have lives left. The last player with lives wins.
--
-- Compliance (docs: casino games policy): no stake, no entry, no pot, no hand
-- rankings; match-only life chips that start equal and only go to the dealer.

local CalledBluff = {}

CalledBluff.SUITS = { "Star", "Moon", "Crown", "Diamond", "Rose" }
CalledBluff.WILD = 0 -- card value for a Wild
CalledBluff.PER_SUIT = 7
CalledBluff.WILDS = 5 -- 5 suits x 7 + 5 Wilds = 40 cards
CalledBluff.LIVES = 5
CalledBluff.MIN_PLAYERS = 3
CalledBluff.MAX_PLAYERS = 8

export type Claim = { count: number, suit: number, by: number } -- by = player index
export type Player = {
	id: number, -- UserId, or a negative id for an AI player
	name: string,
	bot: boolean,
	seat: number, -- table seat index
	lives: number,
	hand: { number }, -- suit index 1-5, or WILD
}
export type Phase = "claim" | "over"
export type State = {
	players: { Player },
	turn: number, -- index into players
	claim: Claim?,
	round: number,
	phase: Phase,
	winner: number?, -- player index
}
export type Action = { kind: "raise", count: number, suit: number } | { kind: "call" }
export type Reveal = {
	claim: Claim,
	caller: number,
	actual: number, -- matching cards incl. Wilds
	loser: number,
	hands: { { number } },
	eliminated: boolean,
}

-- Roblox Random, or anything with NextInteger(min, max) (the unit tests use their own).
type Rng = any

function CalledBluff.newDeck(): { number }
	local deck = {}
	for suit = 1, #CalledBluff.SUITS do
		for _ = 1, CalledBluff.PER_SUIT do
			table.insert(deck, suit)
		end
	end
	for _ = 1, CalledBluff.WILDS do
		table.insert(deck, CalledBluff.WILD)
	end
	return deck
end

local function shuffle(deck: { number }, rng: Rng)
	for i = #deck, 2, -1 do
		local j = rng:NextInteger(1, i)
		deck[i], deck[j] = deck[j], deck[i]
	end
end

function CalledBluff.alive(state: State, index: number): boolean
	return state.players[index].lives > 0
end

-- Deals a new round: each living player gets as many cards as lives left.
function CalledBluff.deal(state: State, rng: Rng)
	local deck = CalledBluff.newDeck()
	shuffle(deck, rng)
	for _, player in state.players do
		player.hand = {}
		for _ = 1, player.lives do
			table.insert(player.hand, table.remove(deck) :: number)
		end
		table.sort(player.hand)
	end
	state.claim = nil
	state.round += 1
end

function CalledBluff.newMatch(players: { Player }, first: number, rng: Rng): State
	assert(#players >= CalledBluff.MIN_PLAYERS and #players <= CalledBluff.MAX_PLAYERS, "player count")
	for _, player in players do
		player.lives = CalledBluff.LIVES
		player.hand = {}
	end
	local state: State = { players = players, turn = first, claim = nil, round = 0, phase = "claim" }
	CalledBluff.deal(state, rng)
	return state
end

function CalledBluff.cardsInPlay(state: State): number
	local total = 0
	for _, player in state.players do
		total += #player.hand
	end
	return total
end

-- Cards that satisfy a claim of `suit` (the suit itself plus Wilds).
function CalledBluff.countSuit(hands: { { number } }, suit: number): number
	local total = 0
	for _, hand in hands do
		for _, card in hand do
			if card == suit or card == CalledBluff.WILD then
				total += 1
			end
		end
	end
	return total
end

-- A raise must be more cards, or the same number of a higher suit. Never more cards
-- than are in play.
function CalledBluff.isHigher(claim: Claim?, count: number, suit: number, inPlay: number): boolean
	if count < 1 or count > inPlay or suit < 1 or suit > #CalledBluff.SUITS then
		return false
	end
	if not claim then
		return true
	end
	return count > claim.count or (count == claim.count and suit > claim.suit)
end

-- The smallest legal raise on `suit` (nil if none fits).
function CalledBluff.minimumCount(claim: Claim?, suit: number, inPlay: number): number?
	local count = if not claim then 1 elseif suit > claim.suit then claim.count else claim.count + 1
	return if count <= inPlay then count else nil
end

local function nextAlive(state: State, from: number): number
	local n = #state.players
	local i = from
	for _ = 1, n do
		i = (i % n) + 1
		if CalledBluff.alive(state, i) then
			return i
		end
	end
	return from
end

-- Checks an action for the player whose turn it is. Returns an error text if refused.
function CalledBluff.check(state: State, action: Action): string?
	if state.phase ~= "claim" then
		return "The match is over."
	end
	if action.kind == "call" then
		return if state.claim then nil else "There is no claim to call yet."
	end
	local raise = action :: any
	if not CalledBluff.isHigher(state.claim, raise.count, raise.suit, CalledBluff.cardsInPlay(state)) then
		return "Your claim has to be higher than the last one."
	end
	return nil
end

-- Applies a checked action. A raise passes the turn; a call returns the reveal, takes
-- a life from the loser, and (unless the match ended) deals the next round, which the
-- loser starts (or the next player, if the loser is out).
function CalledBluff.apply(state: State, action: Action, rng: Rng): Reveal?
	assert(CalledBluff.check(state, action) == nil, "illegal action")
	if action.kind == "raise" then
		local raise = action :: any
		state.claim = { count = raise.count, suit = raise.suit, by = state.turn }
		state.turn = nextAlive(state, state.turn)
		return nil
	end
	local claim = state.claim :: Claim
	local hands = {}
	for i, player in state.players do
		hands[i] = table.clone(player.hand)
	end
	local actual = CalledBluff.countSuit(hands, claim.suit)
	local caller = state.turn
	local loser = if actual >= claim.count then caller else claim.by
	local player = state.players[loser]
	player.lives -= 1
	local eliminated = player.lives <= 0
	local reveal: Reveal = {
		claim = claim,
		caller = caller,
		actual = actual,
		loser = loser,
		hands = hands,
		eliminated = eliminated,
	}
	local living = 0
	local last = 0
	for i in state.players do
		if CalledBluff.alive(state, i) then
			living += 1
			last = i
		end
	end
	if living <= 1 then
		state.phase = "over"
		state.winner = last
		state.claim = nil
		return reveal
	end
	state.turn = if eliminated then nextAlive(state, loser) else loser
	CalledBluff.deal(state, rng)
	return reveal
end

---------------------------------------------------------------- AI players
-- Three styles: careful (calls early), reckless (raises high), sly (bluffs on purpose).
export type Style = "careful" | "reckless" | "sly"
CalledBluff.STYLES = { "careful", "reckless", "sly" } :: { Style }

local STYLE = {
	careful = { callMargin = 0.4, stretch = 0, bluff = 0.1 },
	reckless = { callMargin = 1.6, stretch = 1, bluff = 0.25 },
	sly = { callMargin = 0.9, stretch = 0.5, bluff = 0.45 },
}

-- How many cards of `suit` the AI expects at the table: its own matches plus the
-- average share of the cards it can't see.
local function expected(state: State, me: number, suit: number): number
	local mine = CalledBluff.countSuit({ state.players[me].hand }, suit)
	local unseen = CalledBluff.cardsInPlay(state) - #state.players[me].hand
	local deckSize = #CalledBluff.SUITS * CalledBluff.PER_SUIT + CalledBluff.WILDS
	local share = (CalledBluff.PER_SUIT + CalledBluff.WILDS) / deckSize
	return mine + unseen * share
end

-- What an AI player does on its turn. Uses only its own hand and the public claims.
function CalledBluff.decide(state: State, me: number, style: Style, rng: Rng): Action
	local s = STYLE[style]
	local claim = state.claim
	local inPlay = CalledBluff.cardsInPlay(state)
	if claim then
		local doubt = claim.count - expected(state, me, claim.suit)
		if doubt > s.callMargin then
			return { kind = "call" }
		end
	end
	-- Raise on the suit it holds most of (sometimes a different one, to bluff).
	local best, bestCount = 1, -1
	for suit = 1, #CalledBluff.SUITS do
		local mine = CalledBluff.countSuit({ state.players[me].hand }, suit)
		if mine > bestCount then
			best, bestCount = suit, mine
		end
	end
	if rng:NextInteger(1, 100) <= math.floor(s.bluff * 100) then
		best = rng:NextInteger(1, #CalledBluff.SUITS)
	end
	local options = {}
	for suit = 1, #CalledBluff.SUITS do
		local minimum = CalledBluff.minimumCount(claim, suit, inPlay)
		if minimum then
			local believable = expected(state, me, suit) + s.stretch
			table.insert(options, { suit = suit, count = minimum, fits = minimum <= believable })
		end
	end
	for _, option in options do
		if option.suit == best and option.fits then
			local extra = if s.stretch >= 1 and rng:NextInteger(1, 3) == 1 then 1 else 0
			local count = math.min(option.count + extra, inPlay)
			return { kind = "raise", count = count, suit = option.suit }
		end
	end
	for _, option in options do
		if option.fits then
			return { kind = "raise", count = option.count, suit = option.suit }
		end
	end
	if claim then
		return { kind = "call" }
	end
	local first = options[1]
	return { kind = "raise", count = first.count, suit = first.suit }
end

return CalledBluff
