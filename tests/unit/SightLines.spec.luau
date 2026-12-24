local H = require("./Harness")
local S = require("../../src/shared/Room/SightLines")

-- The Gold Room's camera and table.
local camera = { x = 4.5, y = 12.8, z = -19.5 }
local tbl = { radius = 9, ring = 12.4, top = 3.5 }

local function back(seat)
	local angle = math.rad(36 * seat)
	return { x = 12.9 * math.sin(angle), z = 12.9 * math.cos(angle) }
end

return function()
	H.suite("SightLines", function()
		H.test("the seats in front of the camera are limited", function()
			for _, seat in { 4, 5 } do
				local y = S.maxHeight(camera, back(seat), tbl)
				H.expect(y ~= nil and y > 5.9 and y < 8.5, `seat {seat}: {y}`)
			end
		end)

		H.test("seats beside and across the table are not", function()
			for _, seat in { 1, 2, 3, 6, 7, 8, 9 } do
				H.equal(S.maxHeight(camera, back(seat), tbl), nil)
			end
		end)

		H.test("the line over the allowed height lands at the table's near edge", function()
			local at = { x = 0, z = -12.9 }
			local y = S.maxHeight({ x = 0, y = 12, z = -20 }, at, tbl) :: number
			-- 11 studs from the camera to the edge at z = -9, 7.1 to the chair.
			H.expect(math.abs(y - (12 - 8.5 * 7.1 / 11)) < 1e-6, tostring(y))
		end)
	end)
end
