local H = require("./Harness")
local ChipSpots = require("../../src/shared/Room/ChipSpots")

-- The Gold Room's table (tools/maps/gold-room.luau, tools/models/lounge.py): nine seats 36
-- degrees apart, the dealer at angle 0, all measured from the middle of the table.
local AREA_R, AREA_X, AREA_Z = 6.9, 1.1, 0.7
local CHIP = 0.415 -- radius, inserts included
local TRAY = { inner = 6.788, outer = 8.112, from = 8.9, to = 25.3, wall = 0.4 }
local dealer = { x = 0, z = 10.6 }

-- A point in seat space, in table space.
local function world(seat, x, z)
	local a = math.rad(36 * seat)
	local r = AREA_R + z
	return { x = r * math.sin(a) + x * math.cos(a), z = r * math.cos(a) - x * math.sin(a) }
end

-- The other way round.
local function localTo(seat, p)
	local a = math.rad(36 * seat)
	return {
		x = p.x * math.cos(a) - p.z * math.sin(a),
		z = p.x * math.sin(a) + p.z * math.cos(a) - AREA_R,
	}
end

local function places(seat, right)
	local list = {}
	local first = ChipSpots.PLACES[1]
	local side = ChipSpots.side(world(seat, right * first.x, first.z), dealer)
	for _, place in ChipSpots.PLACES do
		table.insert(list, world(seat, side * right * place.x, place.z))
	end
	return list, side
end

return function()
	H.suite("ChipSpots", function()
		-- Whichever way round the table "right" is, everything below must hold.
		for _, right in { 1, -1 } do
			H.test(`no stack reaches the dealer's trays, the rail or the prize lane ({right})`, function()
				for seat = 1, 9 do
					for _, p in places(seat, right) do
						local r = math.sqrt(p.x ^ 2 + p.z ^ 2)
						local angle = math.abs(math.deg(math.atan2(p.x, p.z)))
						H.expect(r + CHIP < 8.2, `seat {seat} stands on the rail`)
						if r + CHIP > TRAY.inner then
							local gap = (angle - TRAY.to - TRAY.wall) * math.rad(1) * r
							H.expect(gap > CHIP, `seat {seat} touches a tray: {gap}`)
						end
						H.expect(p.z < 0 or math.abs(p.x) - CHIP > 1.2, `seat {seat} is in the lane`)
					end
				end
			end)

			H.test(`no stack stands on cards, on Table Chips or on another stack ({right})`, function()
				local all = {}
				for seat = 1, 9 do
					for i, p in places(seat, right) do
						table.insert(all, { p = p, name = `{seat}.{i}` })
					end
				end
				for i, a in all do
					for j = i + 1, #all do
						local d = math.sqrt((a.p.x - all[j].p.x) ^ 2 + (a.p.z - all[j].p.z) ^ 2)
						H.expect(d > CHIP * 2, `{a.name} touches {all[j].name}: {d}`)
					end
					for seat = 1, 9 do
						local q = localTo(seat, a.p)
						local dx = math.max(math.abs(q.x) - AREA_X, 0)
						local dz = math.max(math.abs(q.z) - AREA_Z, 0)
						H.expect(math.sqrt(dx ^ 2 + dz ^ 2) > CHIP, `{a.name} is on seat {seat}'s cards`)
						-- ChipStacks: rows of four towers, 0.92 apart, inside the card area.
						for column = 0, 3 do
							for row = 0, 2 do
								local tx = (column - 1.5) * 0.92
								local tz = -(AREA_Z + 0.55) - row * 0.92
								local d = math.sqrt((q.x - tx) ^ 2 + (q.z - tz) ^ 2)
								H.expect(d > CHIP * 2, `{a.name} touches seat {seat}'s Table Chips: {d}`)
							end
						end
					end
				end
			end)
		end

		H.test("only the seat with a tray on its chip side swaps sides", function()
			local swapped = 0
			for seat = 1, 9 do
				local _, side = places(seat, 1)
				if side == -1 then
					swapped += 1
				end
			end
			H.equal(swapped, 1)
		end)

		H.test("every chip of the biggest stack has its own slot, with no gap under it", function()
			local heights = {}
			for n = 1, 45 do
				local place, under = ChipSpots.slot(n)
				H.equal(under, heights[place] or 0, `chip {n}`)
				heights[place] = under + 1
			end
			H.equal(heights[1] + heights[2], 45)
		end)
	end)
end
