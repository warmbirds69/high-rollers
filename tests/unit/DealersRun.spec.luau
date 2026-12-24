local H = require("./Harness")
local R = require("../../src/shared/Games/DealersRun")

local function newRng(seed: number)
	return {
		NextNumber = function(_)
			seed = (seed * 1103515245 + 12345) % 2147483648
			return seed / 2147483648
		end,
	}
end

-- A run with these cards still to come, first one first.
local function stacked(count: number, cards: { number })
	local run = R.new(count)
	R.deal(run, newRng(1))
	run.deck = {}
	for i = #cards, 1, -1 do
		table.insert(run.deck, cards[i])
	end
	return run
end

-- Plays a whole game. `habit(run)` plays seat 1; AI players play the rest.
local function play(count: number, rng, habit: ((any) -> boolean)?): (number, number)
	local run = R.new(count)
	local winner, flips = nil, 0
	repeat
		R.deal(run, rng)
		R.flip(run)
		R.flip(run)
		while #R.live(run) > 0 do
			local picks = {}
			for _, i in R.live(run) do
				picks[i] = if i == 1 and habit
					then habit(run)
					else rng:NextNumber() < R.leaveChance(run, i, 0.7 + (i % 5) * 0.2)
			end
			for i, leave in picks do
				R.choose(run, i, leave)
			end
			R.settle(run)
			if #R.live(run) > 0 then
				R.flip(run)
				flips += 1
			end
		end
		winner = R.winner(run)
	until winner
	return winner :: number, flips
end

return function()
	H.suite("DealersRun", function()
		H.test("the deck has two of each number, and the first two cards always differ", function()
			local rng = newRng(5)
			for _ = 1, 300 do
				local run = R.new(3)
				R.deal(run, rng)
				H.expect(#run.deck == 24, "24 cards")
				R.flip(run)
				local second = R.flip(run)
				H.expect(second.hit == nil and run.out[1] ~= run.out[2], "different")
				H.expect(#run.deck == 22, "two cards gone")
			end
		end)

		H.test("a card pays its number x cards out x 10", function()
			local run = stacked(3, { 5, 8, 2 })
			H.expect(R.flip(run).worth == 50, "5 x 10")
			H.expect(R.flip(run).worth == 160, "8 x 20")
			H.expect(R.flip(run).worth == 60, "2 x 30")
			H.expect(run.pile == 270, "all on the pile")
		end)

		H.test("the last run counts double, a tiebreak doesn't", function()
			local run = stacked(3, { 5 })
			run.number = R.ROUNDS
			H.expect(R.flip(run).worth == 100, "double")
			run = stacked(3, { 5 })
			run.number, run.tied = R.ROUNDS, { 1, 2 }
			H.expect(R.flip(run).worth == 50, "not double")
		end)

		H.test("a repeat ends the run and everyone still in gets nothing", function()
			local run = stacked(3, { 5, 8, 5 })
			R.flip(run)
			R.flip(run)
			R.choose(run, 2, true)
			R.settle(run)
			run.pile = 77
			local flip = R.flip(run)
			H.expect(flip.hit == 1 and flip.worth == 0 and flip.lost == 77, "hits the first card")
			H.expect(#R.live(run) == 0 and run.pile == 0, "over")
			H.expect(run.players[2].score == 210 and not run.players[2].caught, "the leaver keeps theirs")
			H.expect(run.players[1].caught and run.players[1].score == 0, "caught")
		end)

		H.test("leavers split the pile and the rest stays on the table", function()
			local run = stacked(4, { 5, 8 })
			run.pile = 100
			for _, i in { 1, 2, 4 } do
				R.choose(run, i, true)
			end
			local split = R.settle(run)
			H.expect(split.each == 33 and #split.left == 3 and run.pile == 1, "33 each, 1 left")
			H.expect(#R.live(run) == 1 and R.live(run)[1] == 3, "one still in")
		end)

		H.test("leaving alone takes everything; not picking means staying", function()
			local run = stacked(3, { 5 })
			run.pile = 90
			R.choose(run, 1, true)
			R.choose(run, 2, false)
			local split = R.settle(run)
			H.expect(split.each == 90 and run.pile == 0, "all of it")
			H.expect(run.players[3].live, "no pick stays")
		end)

		H.test("a pick can't be changed, or made by someone who is out", function()
			local run = stacked(3, { 5 })
			H.expect(R.choose(run, 1, true), "first pick")
			H.expect(not R.choose(run, 1, false), "no changing")
			R.settle(run)
			H.expect(not R.choose(run, 1, true), "already out")
			H.expect(not R.choose(run, 9, true), "nobody there")
		end)

		H.test("risk counts the numbers already on the table", function()
			local run = stacked(3, { 5, 8, 5, 3 })
			H.expect(R.risk(run) == 0, "first card")
			R.flip(run)
			H.expect(R.risk(run) == 0, "second card is always different")
			R.flip(run)
			H.expect(R.bad(run) == 1 and R.risk(run) == 0.5, "one of the two left")
		end)

		H.test("a tie is played off by the tied players only", function()
			local run = R.new(4)
			run.number = R.ROUNDS
			for i, score in { 10, 40, 40, 20 } do
				run.players[i].score = score
			end
			H.expect(R.winner(run) == nil, "tied")
			R.deal(run, newRng(3))
			H.expect(#R.live(run) == 2 and run.players[2].live and run.players[3].live, "just those two")
			run.players[3].score += 5
			H.expect(R.winner(run) == 3, "decided")
			run.number, run.tied = 2, nil
			H.expect(R.winner(run) == nil and run.tied == nil, "not before the last run")
		end)

		H.test("games always end, and no simple habit beats the AI players", function()
			local habits = {
				function(run)
					return #run.out >= 3
				end,
				function(run)
					return #run.out >= 5
				end,
				function(run)
					return R.risk(run) > 0.2
				end,
				function(run)
					return run.pile >= 600
				end,
				function()
					return false
				end,
			}
			for _, count in { 3, 5, 9 } do
				local fair = 1 / count
				for h, habit in habits do
					local rng = newRng(h * 31 + count)
					local wins = 0
					for _ = 1, 400 do
						if play(count, rng, habit) == 1 then
							wins += 1
						end
					end
					H.expect(
						wins / 400 < fair * 1.75 + 0.03,
						`habit {h} wins {wins}/400 with {count} players`
					)
				end
			end
		end)
	end)
end
