local H = require("./Harness")
local B = require("../../src/shared/Games/CalledBluff")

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
		table.insert(list, { id = -i, name = `P{i}`, bot = true, seat = i, lives = 0, hand = {} })
	end
	return list
end

return function()
	H.suite("CalledBluff", function()
		H.test("everyone starts with 50 match chips, a lost call moves 10", function()
			H.equal(B.START_CHIPS, 50, "start")
			H.equal(B.chipsOf(B.LIVES - 1), 40, "after one lost call")
		end)

		H.test("house prize grows 100 per won match up to 500, lucky matches show 1000", function()
			H.equal(B.prizeFor(0, false), 100, "first match")
			H.equal(B.prizeFor(2, false), 300, "after two wins")
			H.equal(B.prizeFor(4, false), 500, "after four wins")
			H.equal(B.prizeFor(12, false), 500, "capped")
			H.equal(B.prizeFor(1, true), 1000, "lucky")
			H.equal(B.prizeFor(2, false), 300, "back to normal after a lucky match")
		end)

		H.test("deal order goes round the table one card at a time from the first player", function()
			local order = B.dealOrder({ 2, 1, 2 }, 2)
			H.equal(table.concat(order, ","), "2,3,1,3,1", "order")
			H.expect(B.landTime(2, false) > B.landTime(1, false), "later cards land later")
			H.expect(B.landTime(1, true) > B.SHUFFLE_TIME, "after the shuffle")
			local times = B.landTimes({ 2, 1, 2 }, 2, false)
			H.equal(#times[1], 2, "player 1 gets two cards")
			H.equal(times[2][1], B.landTime(1, false), "player 2's card is first")
		end)

		H.test("deck has 40 cards with 4 Jokers", function()
			local deck = B.newDeck()
			H.equal(#deck, 40, "size")
			local wilds = 0
			for _, c in deck do
				if c == B.WILD then
					wilds += 1
				end
			end
			H.equal(wilds, 4, "jokers")
		end)

		H.test("new match deals 5 cards and 5 lives each", function()
			local s = B.newMatch(players(4), 1, rng(1))
			H.equal(B.cardsInPlay(s), 20, "20 cards")
			H.equal(s.players[2].lives, 5, "lives")
		end)

		H.test("raises must go higher", function()
			local claim = { count = 3, rank = 2, by = 1 }
			H.equal(B.isHigher(claim, 3, 3, 20), true, "same count higher rank")
			H.equal(B.isHigher(claim, 3, 1, 20), false, "same count lower rank")
			H.equal(B.isHigher(claim, 3, 5, 20), false, "no rank 5")
			H.equal(B.isHigher(claim, 4, 1, 20), true, "more cards")
			H.equal(B.isHigher(claim, 21, 1, 20), false, "more than in play")
			H.equal(B.minimumCount(claim, 1, 20), 4, "min on lower rank")
			H.equal(B.minimumCount(claim, 4, 20), 3, "min on higher rank")
		end)

		H.test("a true claim costs the caller a life; a false one the claimer", function()
			local s = B.newMatch(players(3), 1, rng(2))
			s.players[1].hand = { 1, 11, B.WILD }
			s.players[2].hand = { 21, 2 }
			s.players[3].hand = { 3 }
			B.apply(s, { kind = "raise", count = 4, rank = 1 }, rng(3))
			local reveal = B.apply(s, { kind = "call" }, rng(3))
			assert(reveal)
			H.equal(reveal.actual, 4, "wild counts")
			H.equal(reveal.loser, 2, "caller wrong")
			H.equal(s.players[2].lives, 4, "life lost")
			H.equal(s.players[1].lives, 6, "claimer took the chip")
			H.equal(#s.players[1].hand, 5, "hand capped at 5")
			H.equal(#s.players[2].hand, 4, "fewer cards next round")
			H.equal(s.turn, 2, "loser starts")

			B.apply(s, { kind = "raise", count = B.cardsInPlay(s), rank = 4 }, rng(4))
			local r2 = B.apply(s, { kind = "call" }, rng(4))
			assert(r2)
			H.equal(r2.loser, 2, "bluff caught")
		end)

		H.test("cannot call before any claim", function()
			local s = B.newMatch(players(3), 1, rng(5))
			H.equal(B.check(s, { kind = "call" }) ~= nil, true, "refused")
		end)

		H.test("losses grow by round and are capped at what the loser has", function()
			H.equal(B.roundsFor(3), 8, "small table plays 8 rounds")
			H.equal(B.roundsFor(6), 7, "6 players: 7")
			H.equal(B.roundsFor(9), 6, "full table: 6")
			H.equal(B.lossFor(3, 8), 1, "first third")
			H.equal(B.lossFor(4, 8), 2, "middle third")
			H.equal(B.lossFor(7, 8), 3, "last third")
			H.equal(B.lossFor(6, 6), 3, "full table, last round")
			local s = B.newMatch(players(3), 1, rng(7))
			s.round = 7
			s.players[2].lives = 2
			s.players[1].hand = { 1 }
			s.players[2].hand = { 2 }
			s.players[3].hand = { 3 }
			B.apply(s, { kind = "raise", count = 3, rank = 1 }, rng(7))
			local reveal = B.apply(s, { kind = "call" }, rng(7))
			assert(reveal)
			H.equal(reveal.loser, 1, "bluff caught")
			H.equal(reveal.lost, 3, "three stacks in round 7")
			H.equal(s.players[1].lives, 2, "claimer down to 2")
			H.equal(s.players[2].lives, 5, "caller took 3")
		end)

		H.test("after the last round the most chips wins; ties share", function()
			local s = B.newMatch(players(3), 1, rng(8))
			s.players[1].lives, s.players[2].lives, s.players[3].lives = 6, 6, 3
			B.endOnChips(s)
			H.equal(s.phase, "over", "over")
			H.equal(#(s.winners :: any), 2, "two tied leaders")
			H.equal(s.winner, 1, "first of them")
		end)

		H.test("opening claims scale with the table; two decks from 6 players", function()
			H.equal(B.openingCount(4), 1, "small")
			H.equal(B.openingCount(20), 5, "4 players")
			H.equal(B.openingCount(45), 11, "9 players")
			H.equal(B.isHigher(nil, 4, 1, 20), false, "too low to open")
			H.equal(B.minimumCount(nil, 2, 20), 5, "minimum opening")
			H.equal(B.decksFor(5), 1, "one deck")
			H.equal(B.decksFor(9), 2, "two decks")
			H.equal(#B.newDeck(2), 80, "80 cards")
			local s = B.newMatch(players(9), 1, rng(9))
			H.equal(B.cardsInPlay(s), 45, "everyone gets 5")
		end)

		H.test("AI-only matches always finish with a winner within the round limit", function()
			for seed = 1, 30 do
				local r = rng(seed)
				local s = B.newMatch(players(4), 1, r)
				local steps = 0
				while s.phase ~= "over" and steps < 2000 do
					local action = B.decide(s, s.turn, B.STYLES[(s.turn % 3) + 1], r)
					H.equal(B.check(s, action), nil, "AI action legal")
					B.apply(s, action, r)
					steps += 1
				end
				H.equal(s.phase, "over", `seed {seed} finished`)
				H.equal(s.round <= B.ROUNDS, true, "within the round limit")
				assert(s.winner)
				H.equal(s.players[s.winner].lives > 0, true, "winner alive")
			end
		end)
	end)
end
