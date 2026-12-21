local H = require("./Harness")
local RateLimiter = require("../../src/shared/Util/RateLimiter")

return function()
	H.suite("RateLimiter", function()
		H.test("allows a burst up to capacity, then refuses", function()
			local t = 0
			local limiter = RateLimiter.new(5, 1, function()
				return t
			end)
			for i = 1, 5 do
				H.expect(limiter:check("a"), `call {i} should pass`)
			end
			H.expect(not limiter:check("a"), "6th call should be refused")
		end)

		H.test("100 calls in one instant: exactly capacity pass", function()
			local limiter = RateLimiter.new(5, 1, function()
				return 0
			end)
			local ok = 0
			for _ = 1, 100 do
				if limiter:check("spammer") then
					ok += 1
				end
			end
			H.equal(ok, 5, "accepted count")
		end)

		H.test("refills over time and never above capacity", function()
			local t = 0
			local limiter = RateLimiter.new(5, 1, function()
				return t
			end)
			for _ = 1, 5 do
				limiter:check("a")
			end
			t = 2.5
			H.equal(limiter:remaining("a"), 2, "tokens after 2.5 s")
			t = 1000
			H.equal(limiter:remaining("a"), 5, "capped at capacity")
		end)

		H.test("keys are independent", function()
			local limiter = RateLimiter.new(1, 1, function()
				return 0
			end)
			H.expect(limiter:check("a"))
			H.expect(not limiter:check("a"))
			H.expect(limiter:check("b"), "other key unaffected")
		end)

		H.test("forget resets a key", function()
			local limiter = RateLimiter.new(1, 0.001, function()
				return 0
			end)
			limiter:check("a")
			H.expect(not limiter:check("a"))
			limiter:forget("a")
			H.expect(limiter:check("a"), "fresh bucket after forget")
		end)

		H.test("a clock going backwards does not grant tokens", function()
			local t = 10
			local limiter = RateLimiter.new(1, 1, function()
				return t
			end)
			limiter:check("a")
			t = 0
			H.expect(not limiter:check("a"))
		end)
	end)
end
