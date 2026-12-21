local H = require("./Harness")
local E = require("../../src/shared/Economy/EconomyRules")

local DAY = 86400
local T0 = 20000 * DAY + 3600 -- 01:00 UTC on some day

return function()
	H.suite("EconomyRules", function()
		H.test("vault pays once per UTC day and builds a streak", function()
			local vault = { streak = 0, lastDay = 0 }
			local paid, v1 = E.claimVault(vault, T0)
			H.equal(paid, 100, "day 1")
			H.equal(v1.streak, 1, "streak 1")
			local again = E.claimVault(v1, T0 + 3600 * 20)
			H.equal(again, nil, "same day refused")
			local paid2, v2 = E.claimVault(v1, T0 + DAY)
			H.equal(paid2, 125, "day 2")
			H.equal(v2.streak, 2, "streak 2")
		end)

		H.test("missing a day restarts the streak", function()
			local paid, v = E.claimVault({ streak = 5, lastDay = E.dayOf(T0) - 2 }, T0)
			H.equal(paid, 100, "back to day 1")
			H.equal(v.streak, 1, "streak reset")
		end)

		H.test("the week repeats after day 7", function()
			local v = { streak = 0, lastDay = 0 }
			local amounts = {}
			for d = 0, 8 do
				local paid
				paid, v = E.claimVault(v, T0 + d * DAY)
				table.insert(amounts, paid)
			end
			H.equal(amounts[7], 400, "day 7")
			H.equal(amounts[8], 100, "day 8 = week 2 day 1")
			H.equal(v.streak, 9, "streak keeps counting")
		end)

		H.test("nextVaultDay shows the day the next claim pays", function()
			H.equal(E.nextVaultDay({ streak = 0, lastDay = 0 }, T0), 1, "new")
			H.equal(E.nextVaultDay({ streak = 3, lastDay = E.dayOf(T0) - 1 }, T0), 4, "continuing")
			H.equal(E.nextVaultDay({ streak = 3, lastDay = E.dayOf(T0) }, T0), 3, "claimed today")
			H.equal(E.nextVaultDay({ streak = 3, lastDay = E.dayOf(T0) - 3 }, T0), 1, "broken")
		end)

		H.test("house allowance tops up below 100 once per 24h", function()
			H.equal(E.allowance(40, 0, T0), 260, "first time")
			H.equal(E.allowance(150, 0, T0), 0, "not poor")
			H.equal(E.allowance(40, T0 - 3600, T0), 0, "too soon")
			H.equal(E.allowance(0, T0 - DAY, T0), 300, "a day later")
		end)

		H.test("room visit bonus once per UTC day", function()
			H.equal(E.roomVisitDue(0, T0), true, "never")
			H.equal(E.roomVisitDue(E.dayOf(T0), T0), false, "today")
		end)

		H.test("levels, ranks and prestige", function()
			H.equal((E.levelOf(0)), 1, "start at 1")
			H.equal((E.levelOf(99)), 1, "99 xp")
			H.equal((E.levelOf(100)), 2, "100 xp")
			local level, into, need = E.levelOf(100 + 125 + 10)
			H.equal(level, 3, "level 3")
			H.equal(into, 10, "into level")
			H.equal(need, 150, "need for next")
			H.equal(E.rankOf(1).name, "Newcomer", "1")
			H.equal(E.rankOf(15).name, "Regular", "15")
			H.equal(E.rankOf(76).name, "High Roller", "76")
			H.equal(E.rankOf(150).name, "Legend", "150")
			H.equal(E.prestigeBetween(24, 25), 1, "L25")
			H.equal(E.prestigeBetween(1, 100), 11, "all four")
			H.equal(E.prestigeBetween(25, 49), 0, "none")
		end)

		H.test("table game rewards are fixed; solo pays 3 times a day", function()
			H.equal(E.gameCredits(false, false, 0), 50, "finish")
			H.equal(E.gameCredits(true, false, 9), 80, "win, multiplayer never capped")
			H.equal(E.gameCredits(true, true, 2), 80, "third solo")
			H.equal(E.gameCredits(true, true, 3), 0, "fourth solo")
		end)

		H.test("format adds commas", function()
			H.equal(E.format(1234567), "1,234,567", "commas")
			H.equal(E.format(100), "100", "small")
		end)
	end)
end
