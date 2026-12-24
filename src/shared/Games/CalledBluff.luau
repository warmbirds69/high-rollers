--!strict
-- Called Bluff: the rules, as pure functions shared by the server and the tests.
--
-- Everyone holds a hidden hand. Players take turns making a claim about ALL hands at
-- the table combined ("at least 4 Kings"). On your turn you either RAISE (a bigger
-- claim) or CALL BLUFF on the last claim. Then every hand is shown: if the claim was
-- true the caller loses a chip, otherwise the claimer does, and the other one of the
-- two takes it. Jokers are wild. Each new round deals one card per chip (up to
-- MAX_HAND). The last player with chips wins; after ROUNDS calls (or TIME_LIMIT) the
-- player with the most chips wins, and tied leaders share the House Prize.
--
-- Short games (ayds 2026-12-24: 10 minutes is the absolute most): a call costs a set
-- number of stacks that grows by round (LOSSES, never chosen by a player), opening
-- claims start higher at bigger tables (OPEN_SHARE), and 6+ players play with two decks.
--
-- Compliance (docs: casino games policy): no stake, no entry, no pot, no hand
-- rankings, no all-in; match-only chips that start equal for everyone, move one at a
-- time only through a lost call, and reset when the match ends.

local CalledBluff = {}

-- Real-looking playing cards: Jacks, Queens, Kings and Aces in the four suits, plus
-- Jokers, which are wild. Claims are about ranks ("at least 5 Kings"); suits are only
-- for looks. A card is rank + 10 * suit (suit 0-3: spades, hearts, diamonds, clubs);
-- a Joker is 0.
CalledBluff.RANKS = { "Jack", "Queen", "King", "Ace" }
CalledBluff.RANK_LETTERS = { "J", "Q", "K", "A" }
CalledBluff.WILD = 0 -- a Joker
CalledBluff.PER_RANK = 9
CalledBluff.WILDS = 4 -- 4 ranks x 9 + 4 Jokers = 40 cards
CalledBluff.LIVES = 5
CalledBluff.MAX_HAND = 5 -- you hold one card per chip, never more than this
CalledBluff.MIN_PLAYERS = 3
CalledBluff.MAX_PLAYERS = 9

-- Game length (ayds: short, but long enough that everyone gets to call). A round ends
-- with one call, so small tables play more rounds. After the last round the most
-- chips wins. A lost call costs 1 stack in the first third of the game, 2 in the
-- middle third, 3 at the end.
CalledBluff.ROUNDS = 8 -- the most rounds (3-4 players)
CalledBluff.TIME_LIMIT = 9 * 60 -- hard stop (seconds): the game ends on the chips as they are
CalledBluff.OPEN_SHARE = 0.25 -- the first claim of a round is at least this share of the cards in play
CalledBluff.TWO_DECKS_AT = 6 -- players

function CalledBluff.roundsFor(players: number): number
	return if players <= 4 then 8 elseif players <= 6 then 7 else 6
end

-- Stacks a lost call costs in `round` of `rounds` (always the same for everyone then).
function CalledBluff.lossFor(round: number, rounds: number): number
	local third = math.ceil(rounds / 3)
	return if round <= third then 1 elseif round <= 2 * third then 2 else 3
end

function CalledBluff.decksFor(players: number): number
	return if players >= CalledBluff.TWO_DECKS_AT then 2 else 1
end

-- The smallest opening claim with `inPlay` cards on the table.
function CalledBluff.openingCount(inPlay: number): number
	return math.max(1, math.floor(inPlay * CalledBluff.OPEN_SHARE))
end

-- Match chips (red, match-only, never your own Table Chips): everyone starts with
-- START_CHIPS = LIVES x CHIP_VALUE. A lost call always moves exactly one stack of
-- CHIP_VALUE to the player who won the call; nobody picks an amount.
CalledBluff.CHIP_VALUE = 10
CalledBluff.START_CHIPS = CalledBluff.LIVES * CalledBluff.CHIP_VALUE

-- The House Prize: Table Chips the house puts up (nobody pays in). It starts at
-- PRIZE_STEP and grows by PRIZE_STEP every time a whole match is won at this table, up
-- to PRIZE_MAX. Now and then a lucky match shows PRIZE_LUCKY for that match only, then
-- it goes back to the normal amount. The last player standing gets it, and also keeps
-- the match chips they won (added to their own chips).
CalledBluff.PRIZE_STEP = 100
CalledBluff.PRIZE_MAX = 500
CalledBluff.PRIZE_LUCKY = 1000
CalledBluff.LUCKY_CHANCE = 0.05

-- The dealer's timing (seconds). At the start of a match he shuffles first; every round
-- he deals one card at a time round the table, starting with whoever plays first.
CalledBluff.PUSH_TIME = 2.2 -- before the first shuffle he pushes the House Prize in
CalledBluff.SHUFFLE_TIME = 2.6
CalledBluff.DEAL_STEP = 0.16 -- between two cards (a full table is 45 cards)
CalledBluff.DEAL_RELEASE = 0.7 -- the card leaves his hand this far into its step
CalledBluff.DEAL_FLIGHT = 0.4 -- in the air

-- Who gets each card, in order: one card per player per pass, starting at `first`,
-- skipping players who already have all their cards. counts[i] = cards for player i.
function CalledBluff.dealOrder(counts: { number }, first: number): { number }
	local order = {}
	local n = #counts
	local most = 0
	for _, c in counts do
		most = math.max(most, c)
	end
	for pass = 1, most do
		for k = 0, n - 1 do
			local i = ((first - 1 + k) % n) + 1
			if counts[i] >= pass then
				table.insert(order, i)
			end
		end
	end
	return order
end

-- Seconds from the deal's start until card number `step` (1-based) lands.
function CalledBluff.landTime(step: number, shuffle: boolean): number
	return (if shuffle then CalledBluff.SHUFFLE_TIME else 0)
		+ (step - 1 + CalledBluff.DEAL_RELEASE) * CalledBluff.DEAL_STEP
		+ CalledBluff.DEAL_FLIGHT
end

-- For each player, when each of their cards lands (seconds after the deal starts).
function CalledBluff.landTimes(counts: { number }, first: number, shuffle: boolean): { [number]: { number } }
	local out: { [number]: { number } } = {}
	for step, i in CalledBluff.dealOrder(counts, first) do
		out[i] = out[i] or {}
		table.insert(out[i], CalledBluff.landTime(step, shuffle))
	end
	return out
end

-- How long a whole deal takes.
function CalledBluff.dealTime(cards: number, shuffle: boolean): number
	return CalledBluff.landTime(math.max(cards, 1), shuffle) + 0.3
end

function CalledBluff.chipsOf(lives: number): number
	return lives * CalledBluff.CHIP_VALUE
end

-- The prize for the next match after `won` matches were won at this table; lucky
-- matches show PRIZE_LUCKY.
function CalledBluff.prizeFor(won: number, lucky: boolean): number
	if lucky then
		return CalledBluff.PRIZE_LUCKY
	end
	return math.min((won + 1) * CalledBluff.PRIZE_STEP, CalledBluff.PRIZE_MAX)
end
export type Claim = { count: number, rank: number, by: number } -- by = player index
export type Player = {
	id: number, -- UserId, or a negative id for an AI player
	name: string,
	bot: boolean,
	seat: number, -- table seat index
	lives: number,
	hand: { number }, -- rank index 1-5, or WILD
}
export type Phase = "claim" | "over"
export type State = {
	players: { Player },
	turn: number, -- index into players
	claim: Claim?,
	round: number,
	phase: Phase,
	winner: number?, -- player index (the first of the tied leaders, if any)
	winners: { number }?, -- everyone who shares the win (one player unless tied on chips)
}
export type Action = { kind: "raise", count: number, rank: number } | { kind: "call" }
export type Reveal = {
	claim: Claim,
	caller: number,
	actual: number, -- matching cards incl. Wilds
	loser: number,
	taker: number, -- the player who took the loser's chips
	lost: number, -- stacks that moved
	hands: { { number } },
	eliminated: boolean,
}

-- Roblox Random, or anything with NextInteger(min, max) (the unit tests use their own).
type Rng = any

-- The rank of a card (0 for a Joker) and its suit (0-3, for looks only).
function CalledBluff.rankOf(card: number): number
	return card % 10
end

function CalledBluff.suitOf(card: number): number
	return math.floor(card / 10)
end

function CalledBluff.newDeck(decks: number?): { number }
	local deck = {}
	for _ = 1, decks or 1 do
		for rank = 1, #CalledBluff.RANKS do
			for copy = 1, CalledBluff.PER_RANK do
				table.insert(deck, rank + 10 * ((copy - 1) % 4))
			end
		end
		for _ = 1, CalledBluff.WILDS do
			table.insert(deck, CalledBluff.WILD)
		end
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
	local deck = CalledBluff.newDeck(CalledBluff.decksFor(#state.players))
	shuffle(deck, rng)
	for _, player in state.players do
		player.hand = {}
		for _ = 1, math.min(player.lives, CalledBluff.MAX_HAND) do
			table.insert(player.hand, table.remove(deck) :: number)
		end
		table.sort(player.hand, function(a, b)
			local ra, rb = CalledBluff.rankOf(a), CalledBluff.rankOf(b)
			if ra ~= rb then
				return ra < rb
			end
			return a < b
		end)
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

-- Cards that satisfy a claim of `rank` (the rank itself plus Wilds).
function CalledBluff.countRank(hands: { { number } }, rank: number): number
	local total = 0
	for _, hand in hands do
		for _, card in hand do
			local r = CalledBluff.rankOf(card)
			if r == rank or r == CalledBluff.WILD then
				total += 1
			end
		end
	end
	return total
end

-- A raise must be more cards, or the same number of a higher rank. Never more cards
-- than are in play.
function CalledBluff.isHigher(claim: Claim?, count: number, rank: number, inPlay: number): boolean
	if count < 1 or count > inPlay or rank < 1 or rank > #CalledBluff.RANKS then
		return false
	end
	if not claim then
		return count >= math.min(CalledBluff.openingCount(inPlay), inPlay)
	end
	return count > claim.count or (count == claim.count and rank > claim.rank)
end

-- The smallest legal raise on `rank` (nil if none fits).
function CalledBluff.minimumCount(claim: Claim?, rank: number, inPlay: number): number?
	local count = if not claim
		then CalledBluff.openingCount(inPlay)
		elseif rank > claim.rank then claim.count
		else claim.count + 1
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
	if not CalledBluff.isHigher(state.claim, raise.count, raise.rank, CalledBluff.cardsInPlay(state)) then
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
		state.claim = { count = raise.count, rank = raise.rank, by = state.turn }
		state.turn = nextAlive(state, state.turn)
		return nil
	end
	local claim = state.claim :: Claim
	local hands = {}
	for i, player in state.players do
		hands[i] = table.clone(player.hand)
	end
	local actual = CalledBluff.countRank(hands, claim.rank)
	local caller = state.turn
	local loser = if actual >= claim.count then caller else claim.by
	local taker = if loser == caller then claim.by else caller
	local player = state.players[loser]
	local lost =
		math.min(CalledBluff.lossFor(state.round, CalledBluff.roundsFor(#state.players)), player.lives)
	player.lives -= lost
	state.players[taker].lives += lost
	local eliminated = player.lives <= 0
	local reveal: Reveal = {
		claim = claim,
		caller = caller,
		actual = actual,
		loser = loser,
		taker = taker,
		lost = lost,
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
		state.winners = { last }
		state.claim = nil
		return reveal
	end
	if state.round >= CalledBluff.roundsFor(#state.players) then
		CalledBluff.endOnChips(state)
		return reveal
	end
	state.turn = if eliminated then nextAlive(state, loser) else loser
	CalledBluff.deal(state, rng)
	return reveal
end

-- Ends the game on the chips as they are (after the last round, or at TIME_LIMIT):
-- the most chips wins; tied leaders all win and share the prize.
function CalledBluff.endOnChips(state: State)
	local best = 0
	for _, p in state.players do
		best = math.max(best, p.lives)
	end
	local winners = {}
	for i, p in state.players do
		if p.lives == best and best > 0 then
			table.insert(winners, i)
		end
	end
	state.phase = "over"
	state.claim = nil
	state.winners = winners
	state.winner = winners[1]
end

---------------------------------------------------------------- AI players
-- Three styles: careful (calls early), reckless (raises high), sly (bluffs on purpose).
export type Style = "careful" | "reckless" | "sly"
CalledBluff.STYLES = { "careful", "reckless", "sly" } :: { Style }

local STYLE = {
	careful = { callMargin = 1.0, stretch = 0.5, bluff = 0.1 },
	reckless = { callMargin = 2.0, stretch = 1, bluff = 0.25 },
	sly = { callMargin = 1.4, stretch = 0.8, bluff = 0.45 },
}

-- How many cards of `rank` the AI expects at the table: its own matches plus the
-- average share of the cards it can't see.
local function expected(state: State, me: number, rank: number): number
	local mine = CalledBluff.countRank({ state.players[me].hand }, rank)
	local unseen = CalledBluff.cardsInPlay(state) - #state.players[me].hand
	local deckSize = #CalledBluff.RANKS * CalledBluff.PER_RANK + CalledBluff.WILDS
	local share = (CalledBluff.PER_RANK + CalledBluff.WILDS) / deckSize
	return mine + unseen * share
end

-- What an AI player does on its turn. Uses only its own hand and the public claims.
function CalledBluff.decide(state: State, me: number, style: Style, rng: Rng): Action
	local s = STYLE[style]
	local claim = state.claim
	local inPlay = CalledBluff.cardsInPlay(state)
	if claim then
		local doubt = claim.count - expected(state, me, claim.rank)
		if doubt > s.callMargin then
			return { kind = "call" }
		end
	end
	-- Raise on the rank it holds most of (sometimes a different one, to bluff).
	local best, bestCount = 1, -1
	for rank = 1, #CalledBluff.RANKS do
		local mine = CalledBluff.countRank({ state.players[me].hand }, rank)
		if mine > bestCount then
			best, bestCount = rank, mine
		end
	end
	if rng:NextInteger(1, 100) <= math.floor(s.bluff * 100) then
		best = rng:NextInteger(1, #CalledBluff.RANKS)
	end
	local options = {}
	for rank = 1, #CalledBluff.RANKS do
		local minimum = CalledBluff.minimumCount(claim, rank, inPlay)
		if minimum then
			local believable = expected(state, me, rank) + s.stretch
			table.insert(options, { rank = rank, count = minimum, fits = minimum <= believable })
		end
	end
	for _, option in options do
		if option.rank == best and option.fits then
			local extra = if s.stretch >= 1 and rng:NextInteger(1, 3) == 1 then 1 else 0
			local count = math.min(option.count + extra, inPlay)
			return { kind = "raise", count = count, rank = option.rank }
		end
	end
	for _, option in options do
		if option.fits then
			return { kind = "raise", count = option.count, rank = option.rank }
		end
	end
	if claim then
		return { kind = "call" }
	end
	local first = options[1]
	return { kind = "raise", count = first.count, rank = first.rank }
end

return CalledBluff
