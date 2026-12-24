local H = require("./Harness")
local F = require("../../src/shared/Room/TableFill")

local LIMITS = { seats = 9, min = 3, max = 9 }

return function()
	H.suite("TableFill", function()
		H.test("bots never take more than the seats people left free", function()
			for people = 0, 9 do
				local _, most = F.range(people, LIMITS)
				H.equal(most, 9 - people, `{people} people`)
				H.equal(F.bots(people, 99, LIMITS), 9 - people, `{people} people, too many asked`)
			end
			H.equal(F.bots(3, 6, LIMITS), 6, "3 people, 6 bots")
			H.equal(F.bots(4, 6, LIMITS), 5, "someone sat down before the start")
			H.equal(F.bots(3, 0, LIMITS), 0, "bots off")
		end)

		H.test("a game says when it has too few players", function()
			H.equal(F.problem("X", 3, 0, LIMITS), nil, "3 people, no bots")
			H.equal(F.problem("X", 1, 2, LIMITS), nil, "alone with 2 bots")
			H.equal(
				F.problem("X", 1, 0, LIMITS),
				"X needs at least 3 players. Add 2 more bots or wait for more people.",
				"alone, bots off"
			)
			H.equal(
				F.problem("X", 2, 0, LIMITS),
				"X needs at least 3 players. Add 1 more bot or wait for more people.",
				"someone left before the start"
			)
			assert(F.problem("X", 0, 8, LIMITS), "nobody at the table")
		end)

		H.test("each bot gets its own free seat, the host's seat last", function()
			for people = 1, 8 do
				local free = {}
				for seat = people + 1, 9 do
					table.insert(free, seat)
				end
				for count = 0, #free do
					local picks = F.seats(free, count, 9)
					H.equal(#picks, count, `{count} of {#free}`)
					local seen = {}
					for _, seat in picks do
						assert(table.find(free, seat), "a free seat")
						assert(not seen[seat], "one bot a seat")
						seen[seat] = true
					end
					H.equal(seen[9] == true, count == #free, "host seat only when the table is full")
				end
			end
		end)
	end)
end
