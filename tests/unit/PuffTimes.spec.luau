local H = require("./Harness")
local PuffTimes = require("../../src/shared/Room/PuffTimes")

return function()
	H.suite("PuffTimes", function()
		H.test("always later than now, and the same for everyone asking in between", function()
			local now = 1_798_135_200.25
			for _ = 1, 200 do
				local at = PuffTimes.next(371727695, now)
				H.equal(at > now, true, "later")
				H.equal(PuffTimes.next(371727695, (now + at) / 2), at, "same puff")
				now = at
			end
		end)
		H.test("gaps stay between 10 and 70 seconds and vary", function()
			local low, high = math.huge, 0
			for _, userId in { 1, 371727695, 9876543210 } do
				local last = PuffTimes.next(userId, 1_798_135_200)
				for _ = 1, 300 do
					local at = PuffTimes.next(userId, last)
					low, high = math.min(low, at - last), math.max(high, at - last)
					last = at
				end
			end
			H.equal(low >= 10 and high <= 70, true, `range {low} to {high}`)
			H.equal(high - low > 30, true, "not a steady beat")
		end)
		H.test("two players don't puff together", function()
			local now = 1_798_135_200
			H.equal(PuffTimes.next(11, now) ~= PuffTimes.next(12, now), true, "apart")
		end)
	end)
end
