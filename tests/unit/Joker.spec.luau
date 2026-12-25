local H = require("./Harness")
local R = require("../../src/shared/Games/Joker")

local function newRng(seed: number)
	return {
		NextNumber = function(_)
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end,
	}
end

-- A round with these hands; player 1 pulls from player 2.
local function stacked(hands: { { number } })
	local match = R.new(#hands)
	match.number = 1
	for i, hand in hands do
		match.players[i].hand, match.players[i].live = hand, true
	end
	match.dealt = R.left(match)
	match.mountain, match.full = 1000, 1000
	match.turn, match.from = 1, 2
	return match
end

local function hasPair(hand: { number }): boolean
	local seen = {}
	for _, card in hand do
		if card ~= R.JOKER then
			if seen[R.rankOf(card)] then
				return true
			end
			seen[R.rankOf(card)] = true
		end
	end
	return false
end

return function()
	H.suite("Joker", function()
		H.test("a deal has one Joker, no pairs in a hand, and every card has a partner", function()
			local rng = newRng(7)
			for count = 3, 9 do
				for _ = 1, 40 do
					local match = R.new(count)
					R.deal(match, rng)
					local jokers, ranks = 0, { 0, 0, 0, 0 }
					for _, p in match.players do
						H.expect(not hasPair(p.hand), "no pair to start with")
						for _, card in p.hand do
							if card == R.JOKER then
								jokers += 1
							else
								ranks[R.rankOf(card)] += 1
							end
						end
					end
					H.expect(jokers == 1 and R.left(match) % 2 == 1, "one Joker")
					local worth = 0
					for rank, n in ranks do
						H.expect(n % 2 == 0, "an even number of each")
						worth += R.PAIR[rank] * n / 2
					end
					H.expect(match.mountain == worth, "the mountain holds every pair")
					H.expect(match.turn ~= match.from, "nobody pulls from themselves")
				end
			end
		end)

		H.test("a pair is laid down and paid, and the turn passes on", function()
			local match = stacked({ { 3 }, { 13, 0 }, { 1, 11 } })
			local pull = R.pull(match, 1, newRng(1))
			H.expect(pull.pair ~= nil and pull.won == 300, "a pair of Kings")
			H.expect(match.players[1].score == 300 and match.mountain == 700, "paid from the mountain")
			H.expect(#match.players[1].hand == 0 and #match.players[2].hand == 1, "both cards are gone")
			H.expect(match.turn == 2 and match.from == 3, "next")
		end)

		H.test("a card without a partner stays in the hand", function()
			local match = stacked({ { 3 }, { 0 }, { 13, 1 } })
			local pull = R.pull(match, 1, newRng(1))
			H.expect(
				pull.pair == nil and pull.won == 0 and pull.card == R.JOKER,
				"the Joker pairs with nothing"
			)
			H.expect(#match.players[1].hand == 2 and match.players[1].had, "and now they have it")
			H.expect(match.turn == 3 and match.from == 1, "a player without cards is skipped")
		end)

		H.test("only the player pulled from can push or shuffle, only the puller can reach", function()
			local match = stacked({ { 3 }, { 13, 0 }, { 1, 11 } })
			H.expect(not R.lift(match, 1, 1) and not R.lift(match, 2, 3), "not theirs, not there")
			H.expect(R.lift(match, 2, 2) and match.lift == 2, "up")
			H.expect(R.lift(match, 2, 2) and match.lift == nil, "and down again")
			H.expect(not R.reach(match, 2, 1) and R.reach(match, 1, 2), "the puller reaches")
			H.expect(not R.mix(match, 3, newRng(1)) and R.mix(match, 2, newRng(1)), "shuffle")
			H.expect(match.hover == nil and #match.players[2].hand == 2, "nothing is reached for now")
		end)

		H.test("pointing pays only for the right player, once, and not after holding it", function()
			local match = stacked({ { 3, 2 }, { 13, 0 }, { 1, 11 }, { 12, 1 } })
			match.players[2].had = true
			H.expect(not R.call(match, 2, 1), "had it")
			H.expect(not R.call(match, 1, 1), "not yourself")
			H.expect(R.call(match, 1, 2) and not R.call(match, 1, 3), "once")
			H.expect(R.call(match, 3, 4), "wrong, but nobody says so yet")
			match.players[2].score = 250
			local stuck, lost, right = R.settle(match)
			H.expect(stuck == 2 and lost == 130 and match.players[2].score == 120, "loses half, in tens")
			H.expect(#right == 1 and right[1] == 1 and match.players[1].score == R.CALL, "paid")
		end)

		H.test("it is too late to point when half the cards are gone", function()
			local match = stacked({ { 3 }, { 13, 0 }, { 1, 11 } })
			match.dealt = 10
			H.expect(not R.mayCall(match, 1), "closed")
		end)

		H.test("a tie is played off by the tied players only", function()
			local match = R.new(5)
			match.number = match.rounds
			for i, score in { 10, 40, 40, 20, 0 } do
				match.players[i].score = score
			end
			H.expect(R.winner(match) == nil, "tied")
			R.deal(match, newRng(3))
			H.expect(#R.live(match) == 2 and #match.players[1].hand == 0, "just those two")
			match.players[3].score += 5
			H.expect(R.winner(match) == 3, "decided")
		end)

		H.test("AI games always end, and not too late", function()
			local rng = newRng(11)
			local wins = { 0, 0, 0, 0, 0 }
			local most = 0
			for _ = 1, 300 do
				local match = R.new(5)
				local winner, pulls = nil, 0
				repeat
					R.deal(match, rng)
					local over = false
					while not over do
						match.lift = R.botLift(match, 1, rng)
						over = R.pull(match, R.botPull(match, 1, rng), rng).over
						pulls += 1
					end
					R.settle(match)
					winner = R.winner(match)
				until winner
				wins[winner] += 1
				most = math.max(most, pulls)
			end
			for i, count in wins do
				H.expect(count > 30 and count < 95, `seat {i} wins {count} of 300`)
			end
			H.expect(most < 200, `the longest game took {most} pulls`)
		end)
	end)
end
