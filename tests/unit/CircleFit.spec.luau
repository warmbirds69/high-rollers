local H = require("./Harness")
local CircleFit = require("../../src/shared/Util/CircleFit")

local function near(a: number, b: number, what: string)
	assert(math.abs(a - b) < 1e-6, `{what}: {a} is not {b}`)
end

return function()
	H.suite("CircleFit", function()
		H.test("finds the table's middle although the dealer's side has no seat", function()
			-- The Gold Room: seats every 36 degrees, the dealer at 0.
			local points = {}
			for i = 1, 9 do
				local a = math.rad(36 * i)
				points[i] = { 3 + math.sin(a) * 6.9, -2 + math.cos(a) * 6.9 }
			end
			local x, z = CircleFit.centre(points)
			near(x, 3, "x")
			near(z, -2, "z")
		end)

		H.test("falls back to the average when there is no circle", function()
			local x, z = CircleFit.centre({ { 0, 0 }, { 2, 4 } })
			near(x, 1, "two points x")
			near(z, 2, "two points z")
			x, z = CircleFit.centre({ { 0, 0 }, { 1, 1 }, { 5, 5 } })
			near(x, 2, "a line x")
			near(z, 2, "a line z")
		end)
	end)
end
