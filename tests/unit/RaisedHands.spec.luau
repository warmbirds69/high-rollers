local H = require("./Harness")
local RaisedHands = require("../../src/shared/Room/RaisedHands")

return function()
	H.suite("RaisedHands", function()
		H.test("whoever raised a hand first is at the front", function()
			local line = RaisedHands.sort({
				{ userId = 1, at = 30 },
				{ userId = 2, at = 10 },
				{ userId = 3, at = 20 },
			})
			H.equal(line[1].userId, 2, "first")
			H.equal(line[2].userId, 3, "second")
			H.equal(line[3].userId, 1, "third")
		end)

		H.test("the clock reads minutes and seconds, then hours", function()
			H.equal(RaisedHands.clock(-0.4), "0:00", "never negative")
			H.equal(RaisedHands.clock(7.9), "0:07", "seconds")
			H.equal(RaisedHands.clock(750), "12:30", "minutes")
			H.equal(RaisedHands.clock(3725), "1:02:05", "hours")
		end)
	end)
end
