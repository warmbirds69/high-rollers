local H = require("./Harness")
local S = require("../../src/shared/Games/HotStreak")

local function rng(seed)
	local state = seed
	return {
		NextInteger = function(_, a, b)
			state = (state * 1103515245 + 12345) % 2147483648
			return a + state % (b - a + 1)
		end,
	}
end

local function players(n)
	local list = {}
	for i = 1, n do
		table.insert(list, { id = -i, name = `P{i}`, bot = true, seat = i, hand = {} })
	end
	return list
end

-- A fixed table: P1 holds the given hand, the top card is `top`.
local function fixed(hand, top)
	local s = S.newMatch(players(3), 1, rng(7))
	s.players[1].hand = hand
	s.discard = { top }
	s.suit = S.suitOf(top)
	return s
end

local C = S.card
local SPADE, HEART, DIAMOND, CLUB = 0, 1, 2, 3

return function()
	H.suite("HotStreak", function()
		H.test("deck has 52 different cards and the deal gives 6 each, no 8 up", function()
			local deck = S.newDeck(rng(3))
			H.equal(#deck, 52, "size")
			local seen = {}
			for _, c in deck do
				H.expect(not seen[c], "unique")
				seen[c] = true
			end
			for seed = 1, 30 do
				local s = S.newMatch(players(6), 1, rng(seed))
				H.equal(#s.players[6].hand, 6, "hand size")
				H.expect(S.rankOf(S.top(s)) ~= 8, "no 8 up")
			end
		end)

		H.test("sets must match rank, or the first card the suit", function()
			local s = fixed({ C(5, HEART), C(5, CLUB), C(9, SPADE) }, C(9, HEART))
			H.equal(S.checkPlay(s, 1, { C(5, HEART), C(5, CLUB) }), nil, "first card hearts")
			H.expect(S.checkPlay(s, 1, { C(5, CLUB), C(5, HEART) }) ~= nil, "first card clubs: no")
			H.equal(S.checkPlay(s, 1, { C(9, SPADE) }), nil, "rank match")
			H.expect(S.checkPlay(s, 1, { C(5, HEART), C(9, SPADE) }) ~= nil, "mixed ranks")
			H.expect(S.checkPlay(s, 1, { C(10, HEART) }) ~= nil, "not in hand")
		end)

		H.test("8s are wild and need a suit", function()
			local s = fixed({ C(8, CLUB), C(3, SPADE) }, C(12, HEART))
			H.expect(S.checkPlay(s, 1, { C(8, CLUB) }) ~= nil, "no suit")
			H.equal(S.checkPlay(s, 1, { C(8, CLUB) }, DIAMOND), nil, "with suit")
			S.apply(s, 1, { kind = "play", cards = { C(8, CLUB) }, suit = DIAMOND }, rng(1))
			H.equal(s.suit, DIAMOND, "suit named")
		end)

		H.test("last card sets the suit; streak, chips and score add up", function()
			local s = fixed({ C(5, HEART), C(5, CLUB), C(2, SPADE) }, C(9, HEART))
			local r = S.apply(s, 1, { kind = "play", cards = { C(5, HEART), C(5, CLUB) } }, rng(1))
			H.equal(s.suit, CLUB, "clubs now")
			H.equal(r.streak, 1, "streak 1")
			H.equal(r.chips, 2, "pair: 2 chips")
			H.equal(r.base, 30, "pair base")
			H.equal(r.score, 30, "x1")
			H.equal(r.combo, "Pair", "named")
			H.equal(s.turn, 2, "next player")
		end)

		H.test("chips by combination plus streak bonus", function()
			H.equal(S.chipsFor(1, 1), 1, "single")
			H.equal(S.chipsFor(2, 2), 2, "pair")
			H.equal(S.chipsFor(3, 3), 5, "three +1")
			H.equal(S.chipsFor(4, 5), 8, "four +2")
			H.equal(S.chipsFor(1, 9), 4, "single at 9: +3")
		end)

		H.test("drawing resets only your own streak", function()
			local s = S.newMatch(players(3), 1, rng(4))
			s.players[1].streak = 3
			s.players[2].streak = 4
			S.apply(s, 1, { kind = "draw" }, rng(2))
			H.equal(s.players[1].streak, 0, "mine reset")
			H.equal(s.players[2].streak, 4, "theirs kept")
			H.equal(#s.players[1].hand, 7, "drew one")
		end)

		H.test("going out ends the round, then the match after 3 rounds", function()
			local s = fixed({ C(4, SPADE) }, C(4, HEART))
			s.players[1].streak = 4
			s.players[2].chips = 9
			local left = #s.players[2].hand
			local r = S.apply(s, 1, { kind = "play", cards = { C(4, SPADE) } }, rng(1))
			H.expect(r.wentOut and r.roundOver, "round over")
			H.equal(r.base, 10, "single base")
			H.equal(s.players[1].score, 10 + S.ROUND_WIN_BONUS, "win bonus")
			H.equal(s.players[2].score, -5 * left, "leftover penalty")
			H.equal(s.phase, "roundEnd", "between rounds")
			S.nextRound(s, rng(5))
			H.equal(s.round, 2, "round 2")
			H.equal(s.turn, 2, "next opener")
			H.equal(s.players[1].streak, 0, "streak reset")
			H.equal(s.players[2].chips, 0, "chips reset")
			H.equal(s.players[1].score, 10 + S.ROUND_WIN_BONUS, "score kept")
		end)

		H.test("forge: spends chips, odds grow with chips, holo multiplies", function()
			local s = fixed({ C(6, HEART), C(6, CLUB) }, C(6, SPADE))
			s.players[1].chips = 7
			H.expect(S.checkForge(s, 1, C(6, HEART), 1) ~= nil, "too few")
			H.expect(S.checkForge(s, 1, C(6, HEART), 8) ~= nil, "more than owned")
			H.expect(S.checkForge(s, 1, C(9, HEART), 5) ~= nil, "not in hand")
			H.equal(S.checkForge(s, 1, C(6, HEART), 5), nil, "ok")
			H.equal(S.forgeOdds(5).holo, 0.4, "5 chips 40%")
			H.equal(S.forgeOdds(10).holo, 0.8, "10 chips 80%")
			H.equal(S.forge(s, 1, C(6, HEART), 5, 0.39), "holo", "roll under odds")
			H.equal(s.players[1].chips, 2, "chips spent")
			H.expect(S.checkForge(s, 1, C(6, HEART), 2) ~= nil, "already modified")
			H.equal(S.forge(s, 1, C(6, CLUB), 2, 0.5), "foil", "roll over odds")
			local r = S.apply(s, 1, { kind = "play", cards = { C(6, HEART), C(6, CLUB) } }, rng(1))
			-- pair 30 + foil 10 = 40; x1 x1.5 holo
			H.equal(r.base, 40, "foil adds base")
			H.equal(r.mult, 1.5, "holo multiplies")
			H.equal(#(r.mods or {}), 2, "both fired")
		end)

		H.test("a tie after the last round plays one tiebreaker", function()
			local s = fixed({ C(4, SPADE) }, C(4, HEART))
			s.round = S.ROUNDS
			for _, p in s.players do
				p.hand = if p == s.players[1] then p.hand else {}
			end
			s.players[2].score = 110 -- P1 ends on 10 + 100 = 110
			S.apply(s, 1, { kind = "play", cards = { C(4, SPADE) } }, rng(1))
			H.equal(s.phase, "roundEnd", "tiebreaker next")
			H.expect(s.tiebreak == true, "flagged")
			S.nextRound(s, rng(2))
			H.equal(s.round, S.ROUNDS + 1, "extra round")
		end)

		H.test("AI matches always finish with a winner", function()
			for seed = 1, 40 do
				local r = rng(seed)
				local s = S.newMatch(players(2 + seed % 5), 1, r)
				local steps = 0
				while s.phase ~= "over" and steps < 40000 do
					if s.phase == "roundEnd" then
						S.nextRound(s, r)
					else
						local action = S.decide(s, s.turn)
						H.equal(S.check(s, s.turn, action), nil, "AI move legal")
						S.apply(s, s.turn, action, r)
					end
					steps += 1
				end
				H.equal(s.phase, "over", `seed {seed} finished`)
				H.expect(s.winner ~= nil, "winner")
			end
		end)
	end)
end
