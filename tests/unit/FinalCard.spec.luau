local H = require("./Harness")
local R = require("../../src/shared/Games/FinalCard")

local function newRng(seed: number)
	return {
		NextNumber = function(_)
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end,
	}
end

return function()
	H.suite("FinalCard", function()
		H.test("two tiebreakers first", function()
			H.expect(not R.isDue(0) and not R.isDue(1), "too soon")
			H.expect(R.isDue(2) and R.isDue(3), "after the second")
		end)

		H.test("every card is different, with more cards than players", function()
			local rng = newRng(1)
			for count = 2, 9 do
				for _ = 1, 50 do
					local who = {}
					for i = 1, count do
						who[i] = i
					end
					local seen, final = {}, R.new(who, rng)
					H.expect(#final.cards > count, `{#final.cards} cards for {count}`)
					H.equal(#final.cards, #final.owners, "owners")
					for _, value in final.cards do
						H.expect(not seen[value] and value >= 1 and value <= R.TOP, `card {value}`)
						seen[value] = true
					end
				end
			end
		end)

		H.test("a card is grabbed once, one each, by tied players only", function()
			local final = R.new({ 2, 5 }, newRng(2))
			H.expect(not R.grab(final, 1, 1), "not tied")
			H.expect(not R.grab(final, 2, 99), "no such card")
			H.expect(R.grab(final, 2, 3), "first")
			H.expect(not R.grab(final, 5, 3), "taken")
			H.expect(not R.grab(final, 2, 4), "a second one")
			H.expect(R.grab(final, 5, 4), "another")
			H.equal(R.cardOf(final, 5), 4, "card of")
		end)

		H.test("always one winner, the highest card, and it's open until the last two", function()
			local rng = newRng(3)
			for count = 2, 9 do
				local topFirst = 0
				for _ = 1, 200 do
					local who = {}
					for i = 1, count do
						who[i] = i
					end
					local final = R.new(who, rng)
					for _, i in who do
						H.expect(R.grab(final, i, R.anyCard(final, rng)), "a free card")
					end
					local order, winner = R.settle(final, rng)
					H.equal(#order, count, "everyone's card")
					local best = final.cards[R.cardOf(final, winner) :: number]
					for k, card in order do
						H.expect(final.cards[card] <= best, "highest")
						if final.owners[card] == winner then
							H.expect(k >= count - 1, "one of the last two")
							topFirst += if k < count then 1 else 0
						end
					end
				end
				H.expect(topFirst > 60 and topFirst < 140, `the winner comes first {topFirst} times of 200`)
			end
		end)

		H.test("the whole thing stays short", function()
			for count = 2, 9 do
				local beats, total = R.beats(count)
				H.equal(#beats, count, "beats")
				for k = 2, count do
					H.expect(beats[k] >= beats[k - 1] + R.FLIP, "one at a time")
				end
				H.expect(R.DEAL_TIME + R.THINK_TIME + total < 26, `{total} seconds`)
			end
		end)
	end)
end
