local H = require("./Harness")
local HostActions = require("../../src/shared/Room/HostActions")

return function()
	H.suite("HostActions", function()
		H.test("only the host can act, and only on other players in the room", function()
			H.equal(HostActions.check(1, 1, 2, true), true, "host on a guest")
			H.equal(select(2, HostActions.check(2, 1, 3, true)), "NotHost", "guest")
			H.equal(select(2, HostActions.check(2, 0, 3, true)), "NotHost", "room without a host")
			H.equal(select(2, HostActions.check(1, 1, 1, true)), "Self", "self")
			H.equal(select(2, HostActions.check(1, 1, 2, false)), "NotHere", "gone")
		end)

		H.test("the host and mods pick the game, or anyone when neither is here", function()
			H.equal(HostActions.canPickGame(true, false, true), true, "host")
			H.equal(HostActions.canPickGame(false, true, true), true, "mod")
			H.equal(HostActions.canPickGame(false, false, true), false, "guest")
			H.equal(HostActions.canPickGame(false, false, false), true, "nobody in charge")
		end)

		H.test("every action has a notice and every reason has text", function()
			for _, action in HostActions.ALL do
				assert(HostActions.NOTICE[action], `notice for {action}`)
			end
			for _, reason in { "NotHost", "Self", "Host", "NotHere" } do
				assert((HostActions.REASON_TEXT :: any)[reason], `text for {reason}`)
			end
		end)
	end)
end
