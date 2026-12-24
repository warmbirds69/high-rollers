-- Game length simulation for Called Bluff (not a unit test): lune run tests/sim_bluff
-- Player 1 stands in for a person: counts how often they get a turn where they could call.
local B = require("../src/shared/Games/CalledBluff")
local seed = 12345
local rng = {
	NextInteger = function(_, a, b)
		seed = (seed * 1103515245 + 12345) % 2147483648
		return a + seed % (b - a + 1)
	end,
}
local BOT, HUMAN, HUMAN_MAX, REVEAL, START = 2.75, 5, 10, 5, 5.2
local styles = B.STYLES
for _, n in { 3, 4, 6, 9 } do
	local t = { turns = 0, rounds = 0, worst = 0, normal = 0, fast = 0, chances = 0, none = 0 }
	local games = 400
	for _ = 1, games do
		local list = {}
		for i = 1, n do
			table.insert(list, { id = -i, name = `P{i}`, bot = true, seat = i, lives = 0, hand = {} })
		end
		local s = B.newMatch(list, 1, rng)
		local chances = 0
		local fast = START + B.dealTime(B.cardsInPlay(s), true)
		local normal, slow = fast, fast
		while s.phase == "claim" do
			local me = s.turn == 1
			if me and s.claim then
				chances += 1
			end
			-- Bots: one bot per other seat; normal pace: player 1 is a person (5 s).
			fast += BOT
			normal += if me then HUMAN else BOT
			slow += HUMAN_MAX
			t.turns += 1
			local action = B.decide(s, s.turn, styles[(s.turn % #styles) + 1], rng)
			if B.apply(s, action, rng) then
				fast += REVEAL
				normal += REVEAL
				slow += REVEAL
				if s.phase == "claim" then
					local d = B.dealTime(B.cardsInPlay(s), false)
					fast += d
					normal += d
					slow += d
				end
			end
		end
		t.rounds += s.round
		t.fast += fast
		t.normal += normal
		t.worst = math.max(t.worst, slow)
		t.chances += chances
		if chances == 0 then
			t.none += 1
		end
	end
	print(
		string.format(
			"%d players: %.1f rounds; you could call %.1f times (never: %d%%); AI-only %.1f min, you + AI %.1f min, worst all-humans-max %.1f min",
			n,
			t.rounds / games,
			t.chances / games,
			math.floor(t.none / games * 100),
			t.fast / games / 60,
			t.normal / games / 60,
			t.worst / 60
		)
	)
end
