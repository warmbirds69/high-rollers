local H = require("./Harness")
local Seating = require("../../src/shared/Room/Seating")

local HOST = 5

local function fresh()
	return Seating.new(9, 16, HOST)
end

return function()
	H.suite("Seating", function()
		H.test("joiners fill the audience first, in order", function()
			local s = fresh()
			for userId = 1, 3 do
				local spot = Seating.assignOnJoin(s, userId, false)
				H.equal(spot and spot.kind, "audience", "kind")
				H.equal(spot and spot.index, userId, "index")
			end
		end)

		H.test("seats held for AI players are never given out, except to join the game", function()
			local s = fresh()
			Seating.setHeld(s, { 1, 2 })
			local spot = Seating.request(s, 7, "table", nil, false)
			H.equal(spot and spot.index, 3, "next free seat skips held ones")
			local _, why = Seating.request(s, 8, "table", 1, true)
			H.equal(why, "Taken", "even the host can't pick a held seat")
			local took = Seating.request(s, 8, "table", 2, true, true)
			H.equal(took and took.index, 2, "a table game can move a player in")
			local _, again = Seating.request(s, 9, "table", 2, true, true)
			H.equal(again, "Taken", "never two people in one seat")
			Seating.setHeld(s, {})
			local free = Seating.request(s, 9, "table", 1, true)
			H.equal(free and free.index, 1, "free again once the AI player leaves")
		end)

		H.test("the host is seated in the host seat on join", function()
			local s = fresh()
			local spot = Seating.assignOnJoin(s, 99, true)
			H.equal(spot and spot.kind, "table", "kind")
			H.equal(spot and spot.index, HOST, "index")
		end)

		H.test("a full audience overflows to table seats, never the host seat", function()
			local s = fresh()
			for userId = 1, 16 do
				Seating.assignOnJoin(s, userId, false)
			end
			local seen = {}
			for userId = 17, 24 do
				local spot = Seating.assignOnJoin(s, userId, false)
				H.equal(spot and spot.kind, "table", `user {userId} kind`)
				H.expect(spot ~= nil and spot.index ~= HOST, "not the host seat")
				seen[spot and spot.index or 0] = true
			end
			H.equal(Seating.assignOnJoin(s, 25, false), nil, "25th non-host has nowhere to go")
			local t, a = Seating.counts(s)
			H.equal(t, 8, "table count")
			H.equal(a, 16, "audience count")
			H.equal(Seating.assignOnJoin(s, 26, true) and true, true, "host still fits")
		end)

		H.test("two players asking for the same seat: only the first gets it", function()
			local s = fresh()
			Seating.assignOnJoin(s, 1, false)
			Seating.assignOnJoin(s, 2, false)
			local a = Seating.request(s, 1, "table", 3, false)
			local b, reason = Seating.request(s, 2, "table", 3, false)
			H.equal(a and a.index, 3, "first wins")
			H.equal(b, nil, "second refused")
			H.equal(reason, "Taken", "reason")
			H.equal(Seating.occupant(s, "table", 3), 1, "occupant")
		end)

		H.test("moving frees the old spot; one spot per player", function()
			local s = fresh()
			Seating.assignOnJoin(s, 1, false)
			Seating.request(s, 1, "table", 2, false)
			H.equal(Seating.occupant(s, "audience", 1), nil, "old spot freed")
			Seating.request(s, 1, "table", 4, false)
			H.equal(Seating.occupant(s, "table", 2), nil, "previous table seat freed")
			local t, a = Seating.counts(s)
			H.equal(t + a, 1, "exactly one spot held")
		end)

		H.test("the host seat refuses everyone but the host", function()
			local s = fresh()
			Seating.assignOnJoin(s, 1, false)
			local spot, reason = Seating.request(s, 1, "table", HOST, false)
			H.equal(spot, nil, "refused")
			H.equal(reason, "HostOnly", "reason")
			local hostSpot = Seating.request(s, 2, "table", HOST, true)
			H.equal(hostSpot and hostSpot.index, HOST, "host allowed")
		end)

		H.test("any free table seat skips the host seat for others, prefers it for the host", function()
			local s = fresh()
			for i = 1, 4 do
				Seating.request(s, 100 + i, "table", i, false)
			end
			local spot = Seating.request(s, 1, "table", nil, false)
			H.equal(spot and spot.index, 6, "skips seat 5")
			local hostSpot = Seating.request(s, 2, "table", nil, true)
			H.equal(hostSpot and hostSpot.index, HOST, "host gets seat 5")
		end)

		H.test("bad indexes and repeat requests are refused", function()
			local s = fresh()
			Seating.assignOnJoin(s, 1, false)
			H.equal(select(2, Seating.request(s, 1, "table", 0, false)), "Invalid", "0")
			H.equal(select(2, Seating.request(s, 1, "table", 10, false)), "Invalid", "10")
			H.equal(select(2, Seating.request(s, 1, "audience", 17, false)), "Invalid", "17")
			H.equal(select(2, Seating.request(s, 1, "table", 2.5, false)), "Invalid", "2.5")
			H.equal(select(2, Seating.request(s, 1, "audience", 1, false)), "SameSpot", "same index")
			H.equal(select(2, Seating.request(s, 1, "audience", nil, false)), "SameSpot", "same kind")
		end)

		H.test("a full table reports Full", function()
			local s = fresh()
			for i = 1, 9 do
				if i ~= HOST then
					Seating.request(s, 100 + i, "table", i, false)
				end
			end
			Seating.assignOnJoin(s, 1, false)
			H.equal(select(2, Seating.request(s, 1, "table", nil, false)), "Full", "full")
		end)

		H.test("quick seat takes the first open seat, then the next one round the table", function()
			local s = fresh()
			Seating.request(s, 2, "table", 1, false)
			Seating.setHeld(s, { 3 })
			Seating.assignOnJoin(s, 1, false)
			H.equal(Seating.quick(s, 1, false), 2, "from the audience")
			Seating.request(s, 1, "table", 2, false)
			-- 3 is an AI player's, 5 the host's.
			H.equal(Seating.quick(s, 1, false), 4, "skips the held seat")
			Seating.request(s, 1, "table", 4, false)
			H.equal(Seating.quick(s, 1, false), 6, "skips the host seat")
			Seating.request(s, 1, "table", 9, false)
			H.equal(Seating.quick(s, 1, false), 2, "wraps round past a taken seat")
		end)

		H.test("quick seat gives the host their own seat, and nothing when all are held", function()
			local s = fresh()
			Seating.assignOnJoin(s, 1, false)
			H.equal(Seating.quick(s, 1, true), HOST, "host seat")
			Seating.setHeld(s, { 1, 2, 3, 4, 5, 6, 7, 8, 9 })
			H.equal(Seating.quick(s, 1, true), nil, "none open")
		end)

		H.test("leaving frees the spot for the next joiner", function()
			local s = fresh()
			Seating.assignOnJoin(s, 1, false)
			Seating.release(s, 1)
			local spot = Seating.assignOnJoin(s, 2, false)
			H.equal(spot and spot.index, 1, "reused")
			H.equal(Seating.spotOf(s, 1), nil, "gone")
		end)

		H.test("encode and decode round-trip", function()
			local spot = Seating.decode(Seating.encode({ kind = "audience", index = 12 }))
			H.equal(spot and spot.kind, "audience", "kind")
			H.equal(spot and spot.index, 12, "index")
			H.equal(Seating.decode("lobby:1"), nil, "unknown kind")
			H.equal(Seating.encode(nil), "", "empty")
		end)
	end)
end
