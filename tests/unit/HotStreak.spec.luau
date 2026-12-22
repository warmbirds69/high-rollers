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
		H.test("deck has 52 different cards and the deal gives 7 each, no 8 up", function()
			local deck = S.newDeck(rng(3))
			H.equal(#deck, 52, "size")
			local seen = {}
			for _, c in deck do
				H.expect(not seen[c], "unique")
				seen[c] = true
			end
			for seed = 1, 30 do
				local s = S.newMatch(players(6), 1, rng(seed))
				H.equal(#s.players[6].hand, 7, "hand size")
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
			H.equal(r.chips, 1, "1 chip")
			H.equal(r.base, 50 + 10, "pair base")
			H.equal(r.score, 90, "x1.5")
			H.equal(s.turn, 2, "next player")
		end)

		H.test("chip milestones", function()
			H.equal(S.chipsFor(1), 1, "1")
			H.equal(S.chipsFor(2), 3, "2: +1 +2")
			H.equal(S.chipsFor(5), 6, "5: +1 +5")
			H.equal(S.chipsFor(9), 6, "9: +1 +5")
		end)

		H.test("drawing resets only your own streak", function()
			local s = S.newMatch(players(3), 1, rng(4))
			s.players[1].streak = 3
			s.players[2].streak = 4
			S.apply(s, 1, { kind = "draw" }, rng(2))
			H.equal(s.players[1].streak, 0, "mine reset")
			H.equal(s.players[2].streak, 4, "theirs kept")
			H.equal(#s.players[1].hand, 8, "drew one")
		end)

		H.test("going out ends the round, then the match after 3 rounds", function()
			local s = fixed({ C(4, SPADE) }, C(4, HEART))
			local r = S.apply(s, 1, { kind = "play", cards = { C(4, SPADE) } }, rng(1))
			H.expect(r.wentOut and r.roundOver, "round over")
			H.equal(r.base, 20 + 4 + S.GOING_OUT_BONUS, "bonus")
			H.equal(s.phase, "roundEnd", "between rounds")
			S.nextRound(s, rng(5))
			H.equal(s.round, 2, "round 2")
			H.equal(s.turn, 2, "next opener")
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
			-- pair 50 + 12 + foil 10 + going out 150 = 222; x1.5 pair x1.5 holo
			H.equal(r.base, 222, "foil adds base")
			H.equal(r.mult, 2.25, "holo multiplies")
			H.equal(#(r.mods or {}), 2, "both fired")
		end)

		H.test("AI matches always finish with a winner", function()
			for seed = 1, 40 do
				local r = rng(seed)
				local s = S.newMatch(players(2 + seed % 5), 1, r)
				local steps = 0
				while s.phase ~= "over" and steps < 5000 do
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
