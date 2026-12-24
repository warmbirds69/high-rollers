local H = require("./Harness")
local Leaderboards = require("../../src/shared/Config/Leaderboards")

local function board(id: string)
	for _, b in Leaderboards.list do
		if b.id == id then
			return b
		end
	end
	error(`no board {id}`)
end

return function()
	H.suite("Leaderboards", function()
		H.test("chips get thousands commas", function()
			H.equal(Leaderboards.format(board("Chips"), 950), "950", "small")
			H.equal(Leaderboards.format(board("Chips"), 1234567), "1,234,567", "large")
		end)

		H.test("rooms read naturally", function()
			H.equal(Leaderboards.format(board("Hosts"), 1), "1 room", "one")
			H.equal(Leaderboards.format(board("Hosts"), 12), "12 rooms", "many")
		end)

		H.test("hours round down, with one decimal under 10 h", function()
			local hours = board("Hours")
			H.equal(Leaderboards.format(hours, 1800), "< 1 h", "half an hour")
			H.equal(Leaderboards.format(hours, 3.56 * 3600), "3.5 h", "3.56 h")
			H.equal(Leaderboards.format(hours, 40.9 * 3600), "40 h", "40.9 h")
		end)

		H.test("every board has its own store and a profile field", function()
			local seen = {}
			for _, b in Leaderboards.list do
				H.equal(seen[b.store], nil, `store {b.store} used twice`)
				seen[b.store] = true
				H.equal(type(b.field), "string", "field")
			end
		end)
	end)
end
