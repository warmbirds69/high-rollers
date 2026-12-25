local H = require("./Harness")
local MapChange = require("../../src/shared/Room/MapChange")

return function()
	H.suite("MapChange", function()
		local function ask(wanted: string, state)
			return MapChange.decide({
				current = "GoldRoom",
				next = state.next,
				playing = state.playing == true,
				moving = state.moving == true,
			}, wanted)
		end

		H.test("changes right away while the table is free", function()
			H.equal(ask("Yacht", {}), "Now", "another map")
			H.equal(ask("GoldRoom", {}), "Already", "the same map")
			-- The game just ended and the waiting change hasn't started yet.
			H.equal(ask("SkyJet", { next = "Yacht" }), "Now", "a different one")
		end)

		H.test("waits for a running game to end", function()
			H.equal(ask("Yacht", { playing = true }), "AfterGame", "first ask")
			H.equal(ask("Yacht", { playing = true, next = "Yacht" }), "Waiting", "same again")
			H.equal(ask("SkyJet", { playing = true, next = "Yacht" }), "AfterGame", "another instead")
			H.equal(ask("GoldRoom", { playing = true, next = "Yacht" }), "CallOff", "stay here")
			H.equal(ask("GoldRoom", { playing = true }), "Already", "nothing waiting")
		end)

		H.test("one change at a time", function()
			H.equal(ask("Yacht", { moving = true }), "Busy", "while moving")
			H.equal(ask("GoldRoom", { moving = true, next = "Yacht" }), "Busy", "call off too late")
		end)
	end)
end
