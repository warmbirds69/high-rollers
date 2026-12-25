local H = require("./Harness")
local HostActions = require("../../src/shared/Room/HostActions")

return function()
	H.suite("HostActions", function()
		-- 1 is the host, 2 a mod, 3 and 4 guests.
		H.test("the host can do everything to other players in the room", function()
			for _, action in HostActions.ALL do
				H.equal(HostActions.check(action, 1, false, 1, 3, true), true, action)
			end
			H.equal(select(2, HostActions.check("chatMute", 1, false, 1, 1, true)), "Self", "self")
			H.equal(select(2, HostActions.check("chatMute", 1, false, 1, 3, false)), "NotHere", "gone")
		end)

		H.test("mods do the same, but not mods, removals or anything to the host", function()
			for _, action in HostActions.ALL do
				local hostOnly = action == "modAdd" or action == "modRemove" or action == "remove"
				local ok, reason = HostActions.check(action, 2, true, 1, 3, true)
				H.equal(ok, not hostOnly, action)
				H.equal(reason, if hostOnly then "NotHost" else nil, action)
			end
			H.equal(select(2, HostActions.check("toAudience", 2, true, 1, 1, true)), "Host", "on the host")
		end)

		H.test("everyone else can do nothing", function()
			for _, action in HostActions.ALL do
				H.equal(select(2, HostActions.check(action, 3, false, 1, 4, true)), "NotStaff", action)
				H.equal(select(2, HostActions.check(action, 3, false, 0, 4, true)), "NotStaff", "no host")
			end
		end)

		H.test("the first mod takes over, or whoever has been here longest", function()
			H.equal(
				HostActions.nextHost({
					{ userId = 3, joined = 1 },
					{ userId = 4, joined = 2, mod = 9 },
					{ userId = 5, joined = 7, mod = 8 },
				}),
				5,
				"first mod"
			)
			H.equal(
				HostActions.nextHost({ { userId = 4, joined = 6 }, { userId = 3, joined = 5 } }),
				3,
				"longest here"
			)
			H.equal(
				HostActions.nextHost({ { userId = 3, joined = 1, muted = true }, { userId = 4, joined = 2 } }),
				4,
				"muted people are passed over"
			)
			H.equal(HostActions.nextHost({ { userId = 3, joined = 1, muted = true } }), 3, "nobody else")
			H.equal(HostActions.nextHost({}), nil, "empty room")
		end)

		H.test("the host and mods pick the game, or anyone when neither is here", function()
			H.equal(HostActions.canPickGame(true, false, true), true, "host")
			H.equal(HostActions.canPickGame(false, true, true), true, "mod")
			H.equal(HostActions.canPickGame(false, false, true), false, "guest")
			H.equal(HostActions.canPickGame(false, false, false), true, "nobody in charge")
		end)

		H.test("every action has a notice and every reason has text", function()
			for _, action in HostActions.ALL do
				-- Seat changes are announced by SeatService.
				if action ~= "moveSeat" and action ~= "toAudience" then
					assert(HostActions.NOTICE[action], `notice for {action}`)
				end
			end
			for _, reason in { "NotHost", "NotStaff", "Self", "Host", "NotHere" } do
				assert((HostActions.REASON_TEXT :: any)[reason], `text for {reason}`)
			end
		end)
	end)
end
