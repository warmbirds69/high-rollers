local H = require("./Harness")
local ChipRules = require("../../src/shared/Room/ChipRules")
local SessionShop = require("../../src/shared/Config/SessionShop")

return function()
	H.suite("ChipRules", function()
		H.test("time rewards stop at the hourly cap and restart next hour", function()
			local e = ChipRules.newEarner(0)
			local total = 0
			for i = 1, 29 do
				total += ChipRules.grant(e, ChipRules.tickReward(true, true), i * 120, "time")
			end
			H.equal(total, ChipRules.HOURLY_CAP, "capped within the hour")
			H.equal(ChipRules.grant(e, 20, 3600 + 120 * 31, "time"), 20, "new hour")
		end)

		H.test("host bonus has its own cap", function()
			local e = ChipRules.newEarner(0)
			ChipRules.grant(e, ChipRules.HOURLY_CAP, 1, "time")
			local host = 0
			for i = 1, 10 do
				host += ChipRules.grant(e, ChipRules.HOST_BONUS, i, "host")
			end
			H.equal(host, ChipRules.HOST_CAP, "host cap")
		end)

		H.test("tick reward adds table and activity bonuses", function()
			H.equal(ChipRules.tickReward(false, false), 10, "audience, quiet")
			H.equal(ChipRules.tickReward(true, true), 20, "table, active")
		end)

		H.test("towers: one piece per 10 chips, 40 a tower, capped", function()
			H.equal(#ChipRules.towers(0), 0, "none")
			H.equal(ChipRules.towers(5)[1], 1, "a few chips still show")
			local t = ChipRules.towers(1000)
			H.equal(#t, 3, "100 pieces = 3 towers")
			H.equal(t[1], 40, "full")
			H.equal(t[3], 20, "rest")
			H.equal(#ChipRules.towers(10 ^ 7), ChipRules.MAX_TOWERS, "cap")
		end)

		H.test("format adds commas", function()
			H.equal(ChipRules.format(1250), "1,250", "thousands")
			H.equal(ChipRules.format(999), "999", "small")
			H.equal(ChipRules.format(1000000), "1,000,000", "millions")
		end)
	end)

	H.suite("SessionShop", function()
		local plate = SessionShop.get("nameplate_gold")
		local confetti = SessionShop.get("reaction_confetti")

		H.test("session items: buy once, need enough chips", function()
			H.equal((SessionShop.check(plate, false, 199, false, false, nil, 0)), false, "too poor")
			local ok, _, price = SessionShop.check(plate, false, 200, false, false, nil, 0)
			H.equal(ok, true, "enough")
			H.equal(price, 200, "price")
			local _, reason = SessionShop.check(plate, false, 999, true, false, nil, 0)
			H.equal(reason, "Owned", "already owned")
			local _, reason2 = SessionShop.check(plate, false, 999, false, true, nil, 0)
			H.equal(reason2, "Owned", "keepsake covers the session")
		end)

		H.test("keepsakes use the keepsake price; reactions can't be kept", function()
			local _, _, price = SessionShop.check(plate, true, 5000, false, false, nil, 0)
			H.equal(price, plate.keepsakePrice, "keepsake price")
			local _, owned = SessionShop.check(plate, true, 5000, true, false, nil, 0)
			H.equal(owned, "Owned", "bought this session: can't buy it again as a keepsake")
			local _, kept = SessionShop.check(plate, true, 5000, false, true, nil, 0)
			H.equal(kept, "Owned", "already kept")
			local _, reason = SessionShop.check(confetti, true, 5000, false, false, nil, 0)
			H.equal(reason, "NotKeepsake", "reaction")
		end)

		H.test("reactions have a cooldown", function()
			local _, reason = SessionShop.check(confetti, false, 500, false, false, 10, 12)
			H.equal(reason, "Cooldown", "too soon")
			H.equal((SessionShop.check(confetti, false, 500, false, false, 10, 16)), true, "after")
		end)

		H.test("one Royal Throne per room, and it can't be kept", function()
			local royal = SessionShop.get("seat_royal")
			local _, taken = SessionShop.check(royal, false, 9999, false, false, nil, 0, { taken = true })
			H.equal(taken, "Taken", "someone else has it")
			H.equal(
				(SessionShop.check(royal, false, 9999, false, false, nil, 0, { taken = false })),
				true,
				"free"
			)
			local _, keep = SessionShop.check(royal, true, 99999, false, false, nil, 0)
			H.equal(keep, "NotKeepsake", "legendary is session only")
		end)

		H.test("drinks: timed, again once finished; the Toast needs a drink", function()
			local coupe = SessionShop.get("drink_coupe")
			local toast = SessionShop.get("drink_toast")
			H.equal(coupe.seconds, 600, "10 minutes")
			local _, active = SessionShop.check(coupe, false, 999, true, false, nil, 0)
			H.equal(active, "Owned", "still drinking")
			H.equal((SessionShop.check(coupe, false, 999, false, false, nil, 0)), true, "after it runs out")
			local _, needs = SessionShop.check(toast, false, 999, false, false, nil, 0, { hasNeed = false })
			H.equal(needs, "Needs", "no glass")
			H.equal(
				(SessionShop.check(toast, false, 999, false, false, nil, 0, { hasNeed = true })),
				true,
				"glass"
			)
		end)

		H.test("catalogue is sane", function()
			for _, item in SessionShop.items do
				H.equal(item.price > 0, true, `{item.id} price`)
				if item.keepsakePrice then
					H.equal(item.keepsakePrice > item.price, true, `{item.id} keepsake costs more`)
				end
				local found = false
				for _, c in SessionShop.CATEGORIES do
					found = found or c.id == item.category
				end
				H.equal(found, true, `{item.id} category`)
				if item.kind == "timed" then
					H.equal((item.seconds or 0) > 0, true, `{item.id} duration`)
					H.equal(item.keepsakePrice, nil, `{item.id} timed items are never kept`)
				end
				if item.unique then
					H.equal(item.keepsakePrice, nil, `{item.id} one-per-room items are never kept`)
				end
			end
		end)
	end)
end
