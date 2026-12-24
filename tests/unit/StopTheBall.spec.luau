local H = require("./Harness")
local B = require("../../src/shared/Games/StopTheBall")

local function newRng(seed: number)
	return {
		NextNumber = function(_)
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end,
	}
end

local function alive(n: number)
	local list = {}
	for i = 1, n do
		list[i] = i
	end
	return list
end

-- Plays a whole round of AI players; player 1 can have its own skill.
local function play(list, number, twist, rng, skill, mine)
	local round = B.newRound(B.newParams(list, number, twist, rng))
	for _, i in list do
		B.brake(round, i, B.botTick(round.params, i, if i == 1 and mine then mine else skill, rng))
	end
	B.advance(round, 1e5)
	return round
end

return function()
	H.suite("StopTheBall", function()
		H.test("a lone brake at the right moment stops on the target", function()
			for _, twist in { "warm", "fast", "back", "dark", "move" } do
				local rng = newRng(7)
				local params = B.newParams({ 1, 2, 3 }, 1, twist, rng)
				params.balls = { params.balls[1] }
				local round = B.newRound(params)
				local tick = B.botTick(params, 1, 0, rng)
				H.expect(B.brake(round, 1, tick), "brakes")
				B.advance(round, 1e5)
				H.expect(round.done, "settles")
				local off = B.cm(B.offset(round, round.balls[1]))
				H.expect(off < 2, `{twist}: {off} cm off`)
			end
		end)

		H.test("a late-arriving brake gives the same round as one that was on time", function()
			local params = B.newParams(alive(9), 2, "fast", newRng(3))
			local rng = newRng(11)
			local ticks = {}
			for i = 1, 9 do
				ticks[i] = B.botTick(params, i, 0.1, rng)
			end
			local a, b = B.newRound(params), B.newRound(params)
			for i = 1, 9 do
				B.brake(a, i, ticks[i])
			end
			B.advance(a, 1e5)
			for i = 9, 1, -1 do
				B.advance(b, math.min(ticks[i] + 40, B.WINDOW_TICKS))
				B.brake(b, i, ticks[i])
			end
			B.advance(b, 1e5)
			H.equal(b.doneTick, a.doneTick, "same end")
			H.equal(#b.bumps, #a.bumps, "same bumps")
			for k, ball in a.balls do
				H.equal(b.balls[k].angle, ball.angle, "same place")
			end
		end)

		H.test("one brake each, only inside the window, only for balls in the round", function()
			local round = B.newRound(B.newParams({ 2, 4, 5 }, 1, "warm", newRng(1)))
			H.equal(B.brake(round, 1, 10), false, "not in")
			H.equal(B.brake(round, 2, -1), false, "too early")
			H.equal(B.brake(round, 2, B.WINDOW_TICKS), false, "too late")
			H.equal(B.brake(round, 2, 10), true, "first")
			H.equal(B.brake(round, 2, 12), false, "second")
		end)

		H.test("balls that never brake are stopped by the clock", function()
			local round = B.newRound(B.newParams(alive(4), 1, "warm", newRng(5)))
			B.advance(round, 1e5)
			H.expect(round.done and round.balls[1].late, "late")
			H.expect(round.doneTick * B.TICK < 14, "ends soon after")
		end)

		H.test("every table size gets down to one winner in five rounds or fewer", function()
			for n = B.MIN_BALLS, B.MAX_BALLS do
				local rng = newRng(n)
				local list, rounds = alive(n), 0
				while #list > 1 do
					rounds += 1
					local round = play(list, rounds, "warm", rng, 0.1)
					local rank, lost = B.result(round)
					H.equal(#rank, #list, "all ranked")
					for _, index in lost do
						table.remove(list, table.find(list, index))
					end
				end
				H.equal(#list, 1, "one winner")
				H.expect(rounds <= 5, `{rounds} rounds`)
			end
		end)

		H.test("the target moves only in its own round, and stops with the clock", function()
			local p = B.newParams(alive(3), 4, "move", newRng(2))
			H.expect(B.targetAt(p, 4) ~= B.targetAt(p, 0), "moves")
			H.equal(B.targetAt(p, 20), B.targetAt(p, B.WINDOW), "stops")
		end)

		H.test("good timing beats bad timing", function()
			local wins = { 0, 0 }
			for side, mine in { 0.03, 0.3 } do
				local rng = newRng(99)
				for _ = 1, 60 do
					local list, number = alive(9), 0
					local later = table.clone(B.LATER_TWISTS)
					while #list > 1 and table.find(list, 1) do
						number += 1
						local twist = if number == 1 then "warm" else table.remove(later, 1) or "warm"
						local _, lost = B.result(play(list, number, twist, rng, 0.12, mine))
						for _, index in lost do
							table.remove(list, table.find(list, index))
						end
					end
					if list[1] == 1 then
						wins[side] += 1
					end
				end
			end
			H.expect(wins[1] >= 10 and wins[1] > wins[2] * 2, `good {wins[1]}, bad {wins[2]} of 60`)
		end)
	end)
end
