local H = require("./Harness")
local R = require("../../src/shared/Games/HandsOff")

local function newRng(seed: number)
	return {
		NextNumber = function(_)
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end,
	}
end

local function pick(match, picks: { number })
	for i, pile in picks do
		R.choose(match, i, pile)
	end
	return R.settle(match)
end

-- Plays a whole game. `habit(match)` plays seat 1; AI players play the rest.
local function play(count: number, rng, habit: ((any) -> number)?): number
	local match = R.new(count)
	local winner
	repeat
		R.deal(match)
		for _, i in R.live(match) do
			local pile = if i == 1 and habit
				then habit(match)
				else R.botPick(match, i, 0.7 + (i % 5) * 0.2, rng)
			R.choose(match, i, pile)
		end
		R.settle(match)
		winner = R.winner(match)
	until winner
	return winner
end

return function()
	H.suite("HandsOff", function()
		H.test("there are always fewer piles than players, except with three", function()
			for count = R.MIN_PLAYERS, R.MAX_PLAYERS do
				local piles = #R.base(count)
				H.expect(piles <= math.max(3, count), `{piles} piles for {count}`)
				H.expect(piles <= R.MAX_PILES, "too many piles")
			end
		end)

		H.test("alone takes the pile; two on it get nothing and it grows", function()
			local m = R.new(3)
			R.deal(m)
			local out = pick(m, { 1, 3, 3 })
			H.equal(m.players[1].score, 100, "alone")
			H.equal(m.players[2].score + m.players[3].score, 0, "together")
			H.equal(#out[3].who, 2, "two on the big one")
			H.equal(#out[2].who, 0, "nobody on the middle one")
			R.deal(m)
			H.equal(table.concat(m.piles, " "), "100 400 600", "piles grow")
			H.equal(m.players[1].got, 0, "a new round")
		end)

		H.test("one pick each, only for a pile that is there", function()
			local m = R.new(3)
			R.deal(m)
			H.expect(not R.choose(m, 1, 4), "no fourth pile")
			H.expect(R.choose(m, 1, 2), "first pick")
			H.expect(not R.choose(m, 1, 3), "second pick")
			H.expect(not R.choose(m, 9, 1), "no such player")
		end)

		H.test("the last round doubles every pile", function()
			local m = R.new(3)
			for _ = 1, R.ROUNDS do
				R.deal(m)
			end
			H.expect(R.isLast(m), "last")
			H.equal(m.piles[1], 100 * R.ROUNDS * 2, "doubled")
		end)

		H.test("a tie is played off by the tied players only, at normal size", function()
			local m = R.new(3)
			for _ = 1, R.ROUNDS do
				R.deal(m)
			end
			m.piles = { 100, 100, 300 }
			pick(m, { 1, 2, 2 })
			m.players[2].score, m.players[3].score = 100, 0
			H.equal(R.winner(m), nil, "tied")
			R.deal(m)
			H.equal(table.concat(R.live(m), " "), "1 2", "who plays")
			H.expect(not R.isLast(m), "not doubled")
			H.expect(not R.choose(m, 3, 1), "the third one watches")
			pick(m, { 1, 3 })
			H.equal(R.winner(m), 2, "winner")
		end)

		H.test("piles are settled small to big, and only the ones somebody picked", function()
			local m = R.new(3)
			R.deal(m)
			local beats, total = R.beats(pick(m, { 3, 1, 1 }))
			H.equal(#beats, 2, "beats")
			H.equal(beats[1].pile, 1, "small first")
			H.expect(beats[2].at > beats[1].at and total > beats[2].at, "in order")
		end)

		H.test("the odds add up to one and nothing is a better idea than the rest", function()
			local piles = { 50, 200, 150, 200, 900 }
			for _, count in { 3, 5, 9 } do
				local odds = R.odds(piles, count)
				local sum = 0
				local worth = {}
				for i, o in odds do
					sum += o
					if o > 0.001 then
						table.insert(worth, piles[i] * (1 - o) ^ (count - 1))
					end
				end
				H.expect(math.abs(sum - 1) < 0.01, `sum {sum}`)
				H.expect(
					math.max(table.unpack(worth)) - math.min(table.unpack(worth)) < 1,
					"all worth the same"
				)
			end
		end)

		H.test("no simple habit beats the AI players by much", function()
			local rng = newRng(11)
			for _, count in { 3, 5, 9 } do
				for rank = 0, 2 do
					local wins, games = 0, 500
					for _ = 1, games do
						local winner = play(count, rng, function(m)
							local order = {}
							for i in m.piles do
								table.insert(order, i)
							end
							table.sort(order, function(a, b)
								return if m.piles[a] ~= m.piles[b] then m.piles[a] > m.piles[b] else a > b
							end)
							return order[rank + 1]
						end)
						wins += if winner == 1 then 1 else 0
					end
					local share = wins / games * count
					H.expect(
						share < 1.75,
						`{count} players, always pile {rank + 1} from the top: {share} x fair`
					)
				end
			end
		end)
	end)
end
