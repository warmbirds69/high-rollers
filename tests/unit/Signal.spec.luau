local H = require("./Harness")
local Signal = require("../../src/shared/Util/Signal")

return function()
	H.suite("Signal", function()
		H.test("fires connected handlers with arguments", function()
			local s = Signal.new()
			local got
			s:Connect(function(a, b)
				got = a + b
			end)
			s:Fire(2, 3)
			H.equal(got, 5)
		end)

		H.test("disconnect and once", function()
			local s = Signal.new()
			local count, onceCount = 0, 0
			local c = s:Connect(function()
				count += 1
			end)
			s:Once(function()
				onceCount += 1
			end)
			s:Fire()
			c:Disconnect()
			s:Fire()
			H.equal(count, 1)
			H.equal(onceCount, 1)
		end)

		H.test("an erroring handler does not stop others", function()
			local s = Signal.new()
			local reached = false
			s:Connect(function()
				error("boom")
			end)
			s:Connect(function()
				reached = true
			end)
			s:Fire()
			H.expect(reached)
		end)
	end)
end
