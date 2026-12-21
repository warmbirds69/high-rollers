local H = require("./Harness")
local JoinCode = require("../../src/shared/Room/JoinCode")

local function fakeRandom(seed: number)
	local state = seed
	return {
		NextInteger = function(_, a: number, b: number): number
			state = (state * 1103515245 + 12345) % 2147483648
			return a + state % (b - a + 1)
		end,
	}
end

return function()
	H.suite("JoinCode", function()
		H.test("generated codes are valid and normalize to themselves", function()
			local random = fakeRandom(7)
			for _ = 1, 200 do
				local code = JoinCode.generate(random :: any)
				H.equal(#code, 6, "length")
				H.equal(JoinCode.normalize(code), code, `round trip {code}`)
			end
		end)

		H.test("normalize accepts lower case, spaces and dashes", function()
			H.equal(JoinCode.normalize(" k7m-2q "), nil, "5 characters is too short")
			H.equal(JoinCode.normalize("k7m-2qa"), "K7M2QA", "dash and lower case")
			H.equal(JoinCode.normalize("K7M 2QA"), "K7M2QA", "space")
		end)

		H.test("normalize rejects look-alikes and wrong lengths", function()
			H.equal(JoinCode.normalize("K7M2Q0"), nil, "zero")
			H.equal(JoinCode.normalize("K7M2QO"), nil, "letter O")
			H.equal(JoinCode.normalize("K7M2QI"), nil, "letter I")
			H.equal(JoinCode.normalize("K7M2QAB"), nil, "7 characters")
			H.equal(JoinCode.normalize(""), nil, "empty")
		end)
	end)
end
