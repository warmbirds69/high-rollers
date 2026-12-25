local H = require("./Harness")
local R = require("../../src/shared/Games/Meltdown")

local function newRng(seed: number)
	return {
		NextNumber = function(_)
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end,
	}
end

-- Always the same number, so the spark stops where the test wants it.
local function stopOn(slice: number, slices: number)
	return {
		NextNumber = function(_)
			return (slice - 0.5) / slices
		end,
	}
end

-- Plays a whole game. `habit(match)` plays seat 1; AI players play the rest.
local function play(count: number, rng, habit: ((any) -> boolean)?): (number, number)
	local match = R.new(count)
	local winner, spins = nil, 0
	repeat
		R.deal(match, rng)
		while #R.live(match) > 0 do
			spins += 1
			if R.spin(match, rng).hit then
				break
			end
			local picks = {}
			for _, i in R.live(match) do
				picks[i] = if i == 1 and habit
					then habit(match)
					else rng:NextNumber() < R.leaveChance(match, i, 0.7 + (i % 5) * 0.2)
			end
			for i, leave in picks do
				R.choose(match, i, leave)
			end
			R.settle(match, rng)
		end
		winner = R.winner(match)
	until winner
	return winner :: number, spins
end

return function()
	H.suite("Meltdown", function()
		H.test("the first spin of a round is always safe", function()
			local rng = newRng(5)
			for _ = 1, 300 do
				local match = R.new(3)
				R.deal(match, rng)
				H.expect(#match.hot == 1 and R.risk(match) == 0, "one melted slice, no risk")
				local spin = R.spin(match, rng)
				H.expect(not spin.hit and #match.hot == 2, "safe, and that slice melts")
			end
		end)

		H.test("every safe spin adds more, and the last round doubles it", function()
			local match = R.new(4)
			R.deal(match, stopOn(1, 12))
			H.expect(R.spin(match, stopOn(2, 12)).added == 400, "4 players x 100")
			H.expect(R.spin(match, stopOn(3, 12)).added == 800, "twice that")
			H.expect(match.pile == 1200 and R.share(match) == 300, "shared by four")
			match.number = R.ROUNDS - 1
			R.deal(match, stopOn(1, 12))
			H.expect(R.spin(match, stopOn(2, 12)).added == 800, "double")
		end)

		H.test("a melted slice ends the round and everyone still in gets nothing", function()
			local match = R.new(3)
			R.deal(match, stopOn(1, 12))
			R.spin(match, stopOn(2, 12))
			R.choose(match, 2, true)
			R.settle(match, stopOn(7, 12))
			local spin = R.spin(match, stopOn(7, 12))
			H.expect(spin.hit and spin.lost == 200 and match.pile == 0, "the pile is gone")
			H.expect(match.players[2].score == 100 and not match.players[2].caught, "the leaver keeps theirs")
			H.expect(match.players[1].caught and match.players[1].score == 0, "caught")
			H.expect(#R.live(match) == 0, "over")
		end)

		H.test("leavers take equal shares and each melts a cool slice", function()
			local match = R.new(3)
			R.deal(match, stopOn(1, 12))
			match.pile = 1000
			R.choose(match, 1, true)
			R.choose(match, 2, true)
			R.choose(match, 3, false)
			local split = R.settle(match, stopOn(1, 12))
			H.expect(split.each == 330 and match.pile == 340, "whole tens, the rest stays")
			H.expect(#split.melted == 2 and split.melted[1] == 2 and split.melted[2] == 3, "two new ones")
			H.expect(#R.live(match) == 1, "one still in")
		end)

		H.test("the last cool slice never melts by itself", function()
			local match = R.new(3)
			R.deal(match, stopOn(1, 12))
			for slice = 2, 11 do
				table.insert(match.hot, slice)
			end
			R.choose(match, 1, true)
			H.expect(#R.settle(match, stopOn(1, 12)).melted == 0, "still one cool slice")
		end)

		H.test("a pick can't be changed, or made by someone who is out", function()
			local match = R.new(3)
			R.deal(match, newRng(1))
			H.expect(R.choose(match, 1, true), "first pick")
			H.expect(not R.choose(match, 1, false), "no changing")
			R.settle(match, newRng(1))
			H.expect(not R.choose(match, 1, true), "already out")
			H.expect(not R.choose(match, 9, true), "nobody there")
		end)

		H.test("a tie is played off by the tied players only", function()
			local match = R.new(4)
			match.number = R.ROUNDS
			for i, score in { 10, 40, 40, 20 } do
				match.players[i].score = score
			end
			H.expect(R.winner(match) == nil, "tied")
			R.deal(match, newRng(3))
			H.expect(
				#R.live(match) == 2 and match.players[2].live and match.players[3].live,
				"just those two"
			)
			match.players[3].score += 5
			H.expect(R.winner(match) == 3, "decided")
		end)

		H.test("games always end, and no simple habit beats the AI players", function()
			local habits = {
				function(match)
					return match.spins >= 1
				end,
				function(match)
					return match.spins >= 2
				end,
				function(match)
					return match.spins >= 3
				end,
				function(match)
					return R.risk(match) > 0.3
				end,
				function(match)
					return #R.live(match) == 1
				end,
			}
			for _, count in { 3, 5, 9 } do
				for h, habit in habits do
					local rng = newRng(h * 31 + count)
					local wins = 0
					for _ = 1, 400 do
						if play(count, rng, habit) == 1 then
							wins += 1
						end
					end
					H.expect(
						wins / 400 < 1 / count * 1.75 + 0.03,
						`habit {h} wins {wins}/400 with {count} players`
					)
				end
			end
		end)
	end)
end
