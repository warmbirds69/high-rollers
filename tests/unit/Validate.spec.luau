local H = require("./Harness")
local Validate = require("../../src/shared/Util/Validate")

return function()
	local settings = Validate.struct({
		uiScale = Validate.oneOf({ 0.9, 1, 1.1, 1.25 }),
		reducedMotion = Validate.boolean(),
	})

	H.suite("Validate", function()
		H.test("accepts a well-formed settings payload", function()
			H.expect((Validate.args({ settings }, { uiScale = 1.1, reducedMotion = true })))
		end)

		H.test("rejects the six malformed payloads used in the Gallery", function()
			local bad = {
				"not a table",
				{ uiScale = 1 },
				{ uiScale = 1, reducedMotion = false, admin = true },
				{ uiScale = 3, reducedMotion = false },
				{ uiScale = 0 / 0, reducedMotion = false },
				{ uiScale = 1, reducedMotion = "yes" },
			}
			for i, payload in bad do
				local ok = Validate.args({ settings }, payload)
				H.expect(not ok, `payload {i} should be rejected`)
			end
		end)

		H.test("rejects extra arguments", function()
			H.expect(not Validate.args({ settings }, { uiScale = 1, reducedMotion = false }, "extra"))
		end)

		H.test("rejects missing arguments", function()
			H.expect(not Validate.args({ settings }))
		end)

		H.test("numbers: NaN, infinity, range, integer", function()
			local n = Validate.number({ min = 0, max = 10, integer = true })
			H.expect((n(5)))
			H.expect(not n(0 / 0))
			H.expect(not n(math.huge))
			H.expect(not n(-1))
			H.expect(not n(11))
			H.expect(not n(2.5))
			H.expect(not n("5"))
		end)

		H.test("strings: length counted in characters, invalid UTF-8 rejected", function()
			local s = Validate.string({ maxLength = 5, minLength = 1 })
			H.expect((s("hello")))
			H.expect((s("ééééé")), "5 two-byte characters fit")
			H.expect(not s("hello!"))
			H.expect(not s(""))
			H.expect(not s("\255\254"))
			H.expect(not s(string.rep("a", 100000)), "huge payload refused")
		end)

		H.test("arrays: plain only, size capped, items checked", function()
			local a = Validate.array(Validate.number(), 3)
			H.expect((a({ 1, 2, 3 })))
			H.expect(not a({ 1, 2, 3, 4 }))
			H.expect(not a({ 1, "x" }))
			H.expect(not a({ [1] = 1, [3] = 3 }), "holes rejected")
			H.expect(not a({ x = 1 }), "dictionary rejected")
		end)

		H.test("structs reject metatables and non-string keys", function()
			local t = setmetatable({ uiScale = 1, reducedMotion = false }, {})
			H.expect(not settings(t))
			H.expect(not settings({ [1] = true }))
		end)

		H.test("optional allows nil only", function()
			local o = Validate.optional(Validate.boolean())
			H.expect((o(nil)))
			H.expect((o(true)))
			H.expect(not o(1))
		end)
	end)
end
