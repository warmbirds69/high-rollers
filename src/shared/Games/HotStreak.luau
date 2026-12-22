--!strict
-- Hot Streak: a Crazy Eights-style shedding game where playing well builds a personal
-- streak, streaks earn match-only chips, and every play scores Base x Multiplier.
-- Pure rules, no Roblox services: the server runs them, the tests check them.
--
-- Cards: rank + 20 * suit. Ranks 2-14 (11 J, 12 Q, 13 K, 14 A), suits 0-3 (♠ ♥ ♦ ♣).
--
-- A play is 1-4 cards of the same rank, put down in the order given. It's legal when
-- the rank matches the top card's rank, or the FIRST card put down matches the suit in
-- play. 8s are wild: they go on anything and you name the next suit. Otherwise the LAST
-- card put down sets the next suit. Can't (or won't) play: draw 1, your turn ends and
-- your streak goes back to 0. Other players' turns never touch your streak.
--
-- Every successful play (one turn, however many cards) scores Base x Multiplier: base
-- 10 / 30 / 60 / 100 for a single / pair / three / four of a kind, multiplier x1, and
-- card modifiers on the played cards raise them. It also earns chips (match only):
-- 1 / 2 / 4 / 6 by combination, plus a streak bonus (+1 at 3-4, +2 at 5-6, +3 at 7+).
--
-- A match is ROUNDS rounds of HAND cards. The first player to empty their hand ends the
-- round: +ROUND_WIN_BONUS for them, -LEFTOVER_PENALTY per card left for everyone else.
-- Every round starts fresh (new deal, streaks and chips back to 0); scores carry over.
-- A tie for first after the last round plays one tiebreaker round.

local HotStreak = {}

HotStreak.ROUNDS = 10
HotStreak.HAND = 6
HotStreak.MIN_PLAYERS = 3
HotStreak.MAX_PLAYERS = 6
HotStreak.MAX_SET = 4
HotStreak.WILD_RANK = 8
HotStreak.ROUND_WIN_BONUS = 100
HotStreak.LEFTOVER_PENALTY = 5
HotStreak.SET_BASE = { 10, 30, 60, 100 }
HotStreak.SET_CHIPS = { 1, 2, 4, 6 }
HotStreak.COMBO_NAMES = { "Single", "Pair", "Three of a kind", "Four of a kind" }
HotStreak.RANK_LETTERS = {
	[2] = "2",
	[3] = "3",
	[4] = "4",
	[5] = "5",
	[6] = "6",
	[7] = "7",
	[8] = "8",
	[9] = "9",
	[10] = "10",
	[11] = "J",
	[12] = "Q",
	[13] = "K",
	[14] = "A",
}
HotStreak.SUIT_NAMES = { "Spades", "Hearts", "Diamonds", "Clubs" }

-- Card modifiers, put on a card in your hand at the Forge by spending chips. They
-- count when that card is played, then leave with it. Every roll gives one (never
-- nothing); more chips = better odds of the rare one.
HotStreak.MODS = {
	holo = { name = "Holo", rarity = "Rare", text = "×1.5 multiplier when played" },
	foil = { name = "Gold Foil", rarity = "Common", text = "+10 base points when played" },
}
HotStreak.FORGE_MIN = 2
HotStreak.FORGE_MAX = 10
HotStreak.HOLO_PER_CHIP = 0.08 -- 2 chips 16%, 5 chips 40%, 10 chips 80%

export type Player = {
	id: number,
	name: string,
	bot: boolean,
	seat: number,
	hand: { number },
	score: number,
	chips: number,
	streak: number,
	best: number, -- best streak this match
	plays: number, -- successful plays this match
	roundWins: number,
	mods: { [number]: string }?, -- card -> modifier id (cards in hand only)
}

export type State = {
	players: { Player },
	deck: { number },
	discard: { number }, -- last = top
	suit: number, -- suit in play (0-3)
	round: number,
	turn: number,
	opener: number, -- who started this round
	phase: string, -- "play" | "roundEnd" | "over"
	roundWinner: number?,
	winner: number?,
	tiebreak: boolean?, -- the current round is the tiebreaker
	roundResults: { number }?, -- per player: score change at the last round end
}

export type Action = { kind: string, cards: { number }?, suit: number? }

export type Result = {
	kind: string, -- "play" | "draw"
	by: number,
	cards: { number }?,
	suit: number,
	base: number,
	mult: number,
	score: number,
	chips: number, -- chips earned by this play
	streak: number, -- streak after this action
	wentOut: boolean,
	roundOver: boolean,
	matchOver: boolean,
	mods: { string }?, -- modifiers that fired, in order
	combo: string?,
	roundResults: { number }?, -- per player, when the round ended
}

export type Rng = any -- Random (Roblox) or a test stand-in with :NextInteger / :NextNumber

function HotStreak.rankOf(card: number): number
	return card % 20
end

function HotStreak.suitOf(card: number): number
	return card // 20
end

function HotStreak.card(rank: number, suit: number): number
	return rank + 20 * suit
end

function HotStreak.label(card: number): string
	return HotStreak.RANK_LETTERS[HotStreak.rankOf(card)] or "?"
end

-- Points a card adds to a play's base: number cards their number, J/Q/K 10, A 11.
function HotStreak.value(card: number): number
	local rank = HotStreak.rankOf(card)
	if rank == 14 then
		return 11
	elseif rank > 10 then
		return 10
	end
	return rank
end

-- Extra chips for a play made at `streak` (the streak after this play).
function HotStreak.streakBonus(streak: number): number
	if streak >= 7 then
		return 3
	elseif streak >= 5 then
		return 2
	elseif streak >= 3 then
		return 1
	end
	return 0
end

-- Chips for a play of `count` cards that brings the streak to `streak`.
function HotStreak.chipsFor(count: number, streak: number): number
	return (HotStreak.SET_CHIPS[count] or 0) + HotStreak.streakBonus(streak)
end

function HotStreak.newDeck(rng: Rng): { number }
	local deck = {}
	for suit = 0, 3 do
		for rank = 2, 14 do
			table.insert(deck, HotStreak.card(rank, suit))
		end
	end
	for i = #deck, 2, -1 do
		local j = rng:NextInteger(1, i)
		deck[i], deck[j] = deck[j], deck[i]
	end
	return deck
end

local function draw(s: State, rng: Rng): number?
	if #s.deck == 0 and #s.discard > 1 then
		-- Shuffle the discard pile (all but the top card) back in.
		local top = table.remove(s.discard) :: number
		s.deck = s.discard
		s.discard = { top }
		for i = #s.deck, 2, -1 do
			local j = rng:NextInteger(1, i)
			s.deck[i], s.deck[j] = s.deck[j], s.deck[i]
		end
	end
	return table.remove(s.deck)
end

local function sortHand(hand: { number })
	table.sort(hand, function(a, b)
		local ra, rb = HotStreak.rankOf(a), HotStreak.rankOf(b)
		if ra ~= rb then
			return ra < rb
		end
		return a < b
	end)
end

-- Deals a fresh round: new deck, HAND cards each, one card up (never an 8).
function HotStreak.deal(s: State, rng: Rng)
	s.deck = HotStreak.newDeck(rng)
	s.discard = {}
	for _, p in s.players do
		p.hand = {}
		p.mods = {}
		p.streak = 0
		p.chips = 0
		for _ = 1, HotStreak.HAND do
			table.insert(p.hand, table.remove(s.deck) :: number)
		end
		sortHand(p.hand)
	end
	local up = table.remove(s.deck) :: number
	while HotStreak.rankOf(up) == HotStreak.WILD_RANK do
		table.insert(s.deck, 1, up)
		up = table.remove(s.deck) :: number
	end
	s.discard = { up }
	s.suit = HotStreak.suitOf(up)
	s.phase = "play"
	s.roundWinner = nil
end

function HotStreak.newMatch(players: { Player }, first: number, rng: Rng): State
	for _, p in players do
		p.score = 0
		p.chips = 0
		p.streak = 0
		p.best = 0
		p.plays = 0
		p.roundWins = 0
		p.hand = {}
	end
	local s: State = {
		players = players,
		deck = {},
		discard = {},
		suit = 0,
		round = 1,
		turn = first,
		opener = first,
		phase = "play",
	}
	HotStreak.deal(s, rng)
	return s
end

function HotStreak.top(s: State): number
	return s.discard[#s.discard]
end

-- Why `cards` (in the order given) can't be played right now; nil when it's legal.
function HotStreak.checkPlay(s: State, index: number, cards: { number }, suit: number?): string?
	local p = s.players[index]
	if not p then
		return "Not in this match."
	end
	if #cards < 1 or #cards > HotStreak.MAX_SET then
		return "Play 1 to 4 cards."
	end
	local rank = HotStreak.rankOf(cards[1])
	local seen = {}
	for _, card in cards do
		if seen[card] then
			return "Each card only once."
		end
		seen[card] = true
		if not table.find(p.hand, card) then
			return "That card isn't in your hand."
		end
		if HotStreak.rankOf(card) ~= rank then
			return "All the cards must be the same rank."
		end
	end
	if rank == HotStreak.WILD_RANK then
		if type(suit) ~= "number" or suit < 0 or suit > 3 or suit % 1 ~= 0 then
			return "Pick the next suit for your 8."
		end
		return nil
	end
	local topRank = HotStreak.rankOf(HotStreak.top(s))
	if rank ~= topRank and HotStreak.suitOf(cards[1]) ~= s.suit then
		return `The first card must be a {HotStreak.SUIT_NAMES[s.suit + 1]} or a {HotStreak.label(
			HotStreak.top(s)
		)}.`
	end
	return nil
end

function HotStreak.check(s: State, index: number, action: Action): string?
	if s.phase ~= "play" then
		return "The round isn't being played."
	end
	if s.turn ~= index then
		return "It isn't your turn."
	end
	if action.kind == "draw" then
		return nil
	elseif action.kind == "play" then
		return HotStreak.checkPlay(s, index, action.cards or {}, action.suit)
	end
	return "Unknown move."
end

-- Base and multiplier of a play, with the played cards' modifiers (`mods`: card -> id).
-- Also returns the modifiers that fired, in order, for the show.
function HotStreak.score(cards: { number }, mods: { [number]: string }?): (number, number, { string })
	local base = HotStreak.SET_BASE[#cards] or 0
	local mult = 1
	local fired = {}
	if mods then
		for _, card in cards do
			if mods[card] == "foil" then
				base += 10
				table.insert(fired, "foil")
			end
		end
		for _, card in cards do
			if mods[card] == "holo" then
				mult *= 1.5
				table.insert(fired, "holo")
			end
		end
	end
	return base, mult, fired
end

-- Odds for spending `chips` at the Forge: { holo = p, foil = 1 - p }.
function HotStreak.forgeOdds(chips: number): { holo: number, foil: number }
	local holo = math.clamp(chips * HotStreak.HOLO_PER_CHIP, 0, 1)
	return { holo = holo, foil = 1 - holo }
end

-- Why `index` can't forge `card` with `chips` now; nil when they can.
function HotStreak.checkForge(s: State, index: number, card: number, chips: number): string?
	local p = s.players[index]
	if not p then
		return "Not in this match."
	end
	if s.phase ~= "play" then
		return "Wait for the round to start."
	end
	if chips % 1 ~= 0 or chips < HotStreak.FORGE_MIN or chips > HotStreak.FORGE_MAX then
		return `Put {HotStreak.FORGE_MIN} to {HotStreak.FORGE_MAX} chips on a card.`
	end
	if chips > p.chips then
		return "You don't have that many chips."
	end
	if not table.find(p.hand, card) then
		return "That card isn't in your hand."
	end
	if p.mods and p.mods[card] then
		return "That card already has a modifier."
	end
	return nil
end

-- Spends the chips and rolls the modifier (call checkForge first). `roll` is a number
-- in [0, 1) from the server's random source.
function HotStreak.forge(s: State, index: number, card: number, chips: number, roll: number): string
	local p = s.players[index]
	p.chips -= chips
	local mod = if roll < HotStreak.forgeOdds(chips).holo then "holo" else "foil"
	p.mods = p.mods or {}
	(p.mods :: { [number]: string })[card] = mod
	return mod
end

local function nextTurn(s: State)
	s.turn = (s.turn % #s.players) + 1
end

-- Applies a legal action (call check first). Returns what happened, for the show.
function HotStreak.apply(s: State, index: number, action: Action, rng: Rng): Result
	local p = s.players[index]
	if action.kind == "draw" then
		local card = draw(s, rng)
		if card then
			table.insert(p.hand, card)
			sortHand(p.hand)
		end
		p.streak = 0
		nextTurn(s)
		return {
			kind = "draw",
			by = index,
			suit = s.suit,
			base = 0,
			mult = 0,
			score = 0,
			chips = 0,
			streak = 0,
			wentOut = false,
			roundOver = false,
			matchOver = false,
		}
	end
	local cards = action.cards :: { number }
	for _, card in cards do
		table.remove(p.hand, table.find(p.hand, card) :: number)
		table.insert(s.discard, card)
	end
	local rank = HotStreak.rankOf(cards[1])
	s.suit = if rank == HotStreak.WILD_RANK then action.suit :: number else HotStreak.suitOf(cards[#cards])
	p.streak += 1
	p.best = math.max(p.best, p.streak)
	p.plays += 1
	local earned = HotStreak.chipsFor(#cards, p.streak)
	p.chips += earned
	local wentOut = #p.hand == 0
	local base, mult, fired = HotStreak.score(cards, p.mods)
	if p.mods then
		for _, card in cards do
			p.mods[card] = nil
		end
	end
	local points = math.floor(base * mult + 0.5)
	p.score += points
	local result: Result = {
		kind = "play",
		by = index,
		cards = table.clone(cards),
		suit = s.suit,
		base = base,
		mult = mult,
		score = points,
		chips = earned,
		streak = p.streak,
		wentOut = wentOut,
		roundOver = false,
		matchOver = false,
		mods = fired,
		combo = HotStreak.COMBO_NAMES[#cards],
	}
	if wentOut then
		p.roundWins += 1
		s.roundWinner = index
		result.roundOver = true
		-- Round results: bonus for going out, penalty for cards left.
		local results = {}
		for i, other in s.players do
			local change = if i == index
				then HotStreak.ROUND_WIN_BONUS
				else -HotStreak.LEFTOVER_PENALTY * #other.hand
			other.score += change
			results[i] = change
		end
		s.roundResults = results
		result.roundResults = results
		if s.round >= HotStreak.ROUNDS then
			-- Highest total wins; a tie for first plays one tiebreaker round (once).
			local top = -math.huge
			for _, other in s.players do
				top = math.max(top, other.score)
			end
			local leaders = {}
			for i, other in s.players do
				if other.score == top then
					table.insert(leaders, i)
				end
			end
			if #leaders > 1 and not s.tiebreak then
				s.phase = "roundEnd"
				s.tiebreak = true
			else
				local best = leaders[1]
				for _, i in leaders do
					-- Still tied after the tiebreaker: whoever went out last round wins, else most round wins.
					if i == index then
						best = i
						break
					elseif s.players[i].roundWins > s.players[best].roundWins then
						best = i
					end
				end
				s.phase = "over"
				s.winner = best
				result.matchOver = true
			end
		else
			s.phase = "roundEnd"
		end
	else
		nextTurn(s)
	end
	return result
end

-- Starts the next round (after a roundEnd). The next player round the table opens.
function HotStreak.nextRound(s: State, rng: Rng)
	s.round += 1
	s.roundResults = nil
	s.opener = (s.opener % #s.players) + 1
	s.turn = s.opener
	HotStreak.deal(s, rng)
end

-- Every legal play from a hand, biggest first (used by the AI and the hint glow).
function HotStreak.legalPlays(s: State, index: number): { { cards: { number }, suit: number? } }
	local p = s.players[index]
	local byRank: { [number]: { number } } = {}
	for _, card in p.hand do
		local rank = HotStreak.rankOf(card)
		byRank[rank] = byRank[rank] or {}
		table.insert(byRank[rank], card)
	end
	local topRank = HotStreak.rankOf(HotStreak.top(s))
	local plays = {}
	for rank, group in byRank do
		if rank == HotStreak.WILD_RANK then
			continue
		end
		if rank == topRank then
			table.insert(plays, { cards = table.clone(group) })
		else
			-- Lead with a card of the suit in play, if there is one.
			for i, card in group do
				if HotStreak.suitOf(card) == s.suit then
					local ordered = { card }
					for j, other in group do
						if j ~= i then
							table.insert(ordered, other)
						end
					end
					table.insert(plays, { cards = ordered })
					break
				end
			end
		end
	end
	local eights = byRank[HotStreak.WILD_RANK]
	if eights then
		table.insert(plays, { cards = table.clone(eights), suit = 0 })
	end
	table.sort(plays, function(a, b)
		local wildA = HotStreak.rankOf(a.cards[1]) == HotStreak.WILD_RANK
		local wildB = HotStreak.rankOf(b.cards[1]) == HotStreak.WILD_RANK
		if wildA ~= wildB then
			return wildB -- keep 8s for last
		end
		if #a.cards ~= #b.cards then
			return #a.cards > #b.cards
		end
		return HotStreak.value(a.cards[1]) > HotStreak.value(b.cards[1])
	end)
	return plays
end

-- The AI: plays its biggest legal set (8s last, naming the suit it holds most of),
-- otherwise draws.
function HotStreak.decide(s: State, index: number): Action
	local plays = HotStreak.legalPlays(s, index)
	local pick = plays[1]
	if not pick then
		return { kind = "draw" }
	end
	if HotStreak.rankOf(pick.cards[1]) == HotStreak.WILD_RANK then
		local counts = { 0, 0, 0, 0 }
		for _, card in s.players[index].hand do
			if HotStreak.rankOf(card) ~= HotStreak.WILD_RANK then
				counts[HotStreak.suitOf(card) + 1] += 1
			end
		end
		local best = 1
		for suit = 2, 4 do
			if counts[suit] > counts[best] then
				best = suit
			end
		end
		return { kind = "play", cards = pick.cards, suit = best - 1 }
	end
	return { kind = "play", cards = pick.cards }
end

return HotStreak
