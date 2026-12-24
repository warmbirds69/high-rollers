-- Game length simulation for Called Bluff (not a unit test): lune run tests/sim_bluff
local B = require("../src/shared/Games/CalledBluff")
local seed = 12345
local rng = {
	NextInteger = function(_, a, b)
		seed = (seed * 1103515245 + 12345) % 2147483648
		return a + seed % (b - a + 1)
	end,
}
local styles = B.STYLES
for _, n in { 3, 4, 6, 9 } do
	local totals = { turns = 0, rounds = 0, worst = 0, sumFast = 0, sumSlow = 0, elim = 0 }
	local games = 400
	for _ = 1, games do
		local list = {}
		for i = 1, n do
			table.insert(list, { id = -i, name = `P{i}`, bot = true, seat = i, lives = 0, hand = {} })
		end
		local s = B.newMatch(list, 1, rng)
		local turns, roundTurns = 0, 0
		local fast = 2.6 + B.dealTime(B.cardsInPlay(s), true) -- push + shuffle + deal
		local slow = fast
		while s.phase == "claim" do
			local style = styles[(s.turn % #styles) + 1]
			local action = B.decide(s, s.turn, style, rng)
			turns += 1
			roundTurns += 1
			local r = B.apply(s, action, rng)
			if r then
				fast += roundTurns * 1.8 + 5
				slow += roundTurns * 10 + 5
				roundTurns = 0
				if s.phase == "claim" then
					fast += B.dealTime(B.cardsInPlay(s), false)
					slow += B.dealTime(B.cardsInPlay(s), false)
				end
			end
		end
		totals.turns += turns
		totals.rounds += s.round
		totals.sumFast += fast
		totals.sumSlow += slow
		totals.worst = math.max(totals.worst, slow)
		if s.winners and #s.winners == 1 and s.round < B.ROUNDS then
			totals.elim += 1
		end
	end
	print(
		string.format(
			"%d players: %.1f turns/game, %.1f rounds; AI-only %.1f min; all humans using full 10 s turns %.1f min (worst %.1f); ended early by knockout %d%%",
			n,
			totals.turns / games,
			totals.rounds / games,
			totals.sumFast / games / 60,
			totals.sumSlow / games / 60,
			totals.worst / 60,
			math.floor(totals.elim / games * 100)
		)
	)
end
