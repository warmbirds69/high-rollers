local H = require("./Harness")
local ChipRules = require("../../src/shared/Room/ChipRules")
local SessionShop = require("../../src/shared/Config/SessionShop")
local Passes = require("../../src/shared/Config/Passes")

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

		H.test("towers: real denominations that add up to the balance", function()
			H.equal(#ChipRules.towers(0), 0, "none")
			local function total(towers)
				local sum, pieces = 0, 0
				for _, t in towers do
					sum += t.value * t.count
					pieces += t.count
				end
				return sum, pieces
			end
			for _, balance in { 1, 7, 100, 337, 1640, 25000, 99999 } do
				H.equal((total(ChipRules.towers(balance))), balance, `adds up to {balance}`)
			end
			local t = ChipRules.towers(1640)
			H.equal(t[1].value, 1000, "largest first")
			H.equal(t[2].value, 500, "then 500")
			H.equal(t[3].value, 100, "one 100")
			H.equal(t[4].value, 25, "then 25s")
			H.equal(t[4].count, 1, "one 25")
			local big = ChipRules.towers(45000)
			H.equal(#big, 5, "45 chips of 1,000 = 4 towers of 10 + 5")
			H.equal(big[5].count, 5, "rest")
			local _, pieces = total(ChipRules.towers(10 ^ 7))
			H.equal(pieces, ChipRules.MAX_PIECES, "capped")
		end)

		H.test("solo House Prizes stop after three an hour", function()
			local paid = {}
			for i = 1, 3 do
				H.equal(ChipRules.takeSoloPrize(paid, 1000 + i), true, `prize {i}`)
			end
			H.equal(ChipRules.takeSoloPrize(paid, 2000), false, "fourth")
			H.equal(ChipRules.takeSoloPrize(paid, 1001 + 3600), true, "an hour after the first")
		end)

		H.test("format adds commas", function()
			H.equal(ChipRules.format(1250), "1,250", "thousands")
			H.equal(ChipRules.format(999), "999", "small")
			H.equal(ChipRules.format(1000000), "1,000,000", "millions")
		end)
	end)

	H.suite("SessionShop", function()
		H.test("every retired item becomes one that is sold, in the same category", function()
			for old, new in SessionShop.REPLACED do
				local item = SessionShop.get(new) :: any
				H.equal(SessionShop.get(old), nil, old)
				H.expect(item ~= nil and string.find(old, item.category, 1, true) == 1, new)
			end
			local items = { owned = { "aura_golddust", "aura_fire" }, worn = { aura = "aura_golddust" } }
			SessionShop.replaceRetired(items)
			H.equal(table.concat(items.owned, ","), "aura_fire", "no doubles")
			H.equal(items.worn.aura, "aura_fire", "still worn")
		end)

		local plate = SessionShop.get("nameplate_gold")
		local confetti = SessionShop.get("reaction_confetti")

		H.test("wearables: bought once, need enough chips", function()
			H.equal((SessionShop.check(plate, plate.price - 1, false)), false, "too poor")
			local ok, _, price = SessionShop.check(plate, plate.price, false)
			H.equal(ok, true, "enough")
			H.equal(price, plate.price, "price")
			local _, reason = SessionShop.check(plate, 99999, true)
			H.equal(reason, "Owned", "already owned")
		end)

		H.test("retired items become their replacement, once, owned and worn", function()
			for old, new in SessionShop.REPLACED do
				H.equal(SessionShop.get(old), nil, `{old} left the shop`)
				local category = SessionShop.get(new).category
				local items = { owned = { old, new }, worn = { [category] = old } }
				SessionShop.replaceRetired(items)
				H.equal(#items.owned, 1, "no duplicate")
				H.equal(items.owned[1], new, "swapped")
				H.equal(items.worn[category], new, "worn swapped")
			end
		end)

		H.test("reactions are packs of plays with a cooldown", function()
			H.equal(confetti.uses, 5, "five plays a pack")
			H.equal((SessionShop.check(confetti, 500, true)), true, "buy more any time")
			local _, none = SessionShop.checkUse(confetti, 0, nil, 0)
			H.equal(none, "NoUses", "out of plays")
			local _, reason = SessionShop.checkUse(confetti, 3, 10, 12)
			H.equal(reason, "Cooldown", "too soon")
			H.equal((SessionShop.checkUse(confetti, 3, 10, 16)), true, "after")
		end)

		H.test("uses round-trip through the attribute", function()
			local text =
				SessionShop.encodeUses({ reaction_hearts = 2, drink_toast = 5, reaction_confetti = 0 })
			H.equal(text, "drink_toast=5,reaction_hearts=2", "sorted, zeros dropped")
			local back = SessionShop.decodeUses(text)
			H.equal(back.drink_toast, 5, "toast")
			H.equal(back.reaction_hearts, 2, "hearts")
		end)

		H.test("one Royal Throne per room", function()
			local royal = SessionShop.get("seat_royal")
			local _, taken = SessionShop.check(royal, 99999, false, { taken = true })
			H.equal(taken, "Taken", "someone else has it")
			H.equal((SessionShop.check(royal, 99999, false, { taken = false })), true, "free")
		end)

		H.test("drinks: a number of chugs, again once finished; needs-a-drink rule", function()
			local coupe = SessionShop.get("drink_soda")
			-- An item that needs a drink in hand (none in the shop right now; the rule stays).
			local toast =
				{ id = "test_toast", kind = "uses", needs = "drink", cooldown = 0, price = 1 } :: any
			H.equal(coupe.sips, 8, "8 chugs")
			H.equal(
				(SessionShop.get("drink_grape") :: any).sips > coupe.sips,
				true,
				"the pricier drink has more"
			)
			local _, active = SessionShop.check(coupe, 999, true)
			H.equal(active, "Owned", "still drinking")
			H.equal((SessionShop.check(coupe, 999, false)), true, "after it runs out")
			H.equal((SessionShop.check(toast, 999, false)), true, "toasts can be bought any time")
			local _, needs = SessionShop.checkUse(toast, 5, nil, 0, { hasNeed = false })
			H.equal(needs, "Needs", "no glass")
			H.equal((SessionShop.checkUse(toast, 5, nil, 0, { hasNeed = true })), true, "glass")
		end)

		H.test("a round: needs someone at the table, the chips and a pause between rounds", function()
			local soda = SessionShop.get("drink_soda") :: any
			local price = soda.roundPrice
			local ok, _, cost = SessionShop.checkRound(soda, price, 3, nil, 0)
			H.equal(ok, true, "can buy")
			H.equal(cost, price, "one price for the whole table")
			local _, poor = SessionShop.checkRound(soda, price - 1, 3, nil, 0)
			H.equal(poor, "TooPoor", "too few chips")
			local _, nobody = SessionShop.checkRound(soda, price, 0, nil, 0)
			H.equal(nobody, "NoTable", "empty table")
			local _, soon = SessionShop.checkRound(soda, price, 3, 100, 101)
			H.equal(soon, "RoundSoon", "too soon")
			H.equal(
				(SessionShop.checkRound(soda, price, 3, 100, 100 + SessionShop.ROUND_COOLDOWN)),
				true,
				"after the pause"
			)
			local _, chair = SessionShop.checkRound(SessionShop.get("seat_velvet"), 99999, 3, nil, 0)
			H.equal(chair, "Unknown", "only drinks come in rounds")
			H.equal(SessionShop.ROUND_COOLDOWN > SessionShop.ROUND_TIMES.over, true, "rounds never overlap")
		end)

		H.test("VIP has four things to wear and the wheel eight emotes", function()
			H.equal(#SessionShop.ofPass("vip"), 4, "VIP")
			local wheel = SessionShop.wheel()
			H.equal(#wheel, 8, "wheel")
			for _, item in wheel do
				H.equal(type(item.symbol), "string", `{item.id} symbol`)
			end
			H.equal((SessionShop.checkUse(wheel[8], math.huge, nil, 0)), true, "no pack needed")
		end)

		H.test("catalogue is sane", function()
			for _, item in SessionShop.items do
				if item.pass then
					H.equal(Passes.get(item.pass) ~= nil, true, `{item.id} pass exists`)
					local _, sold = SessionShop.check(item, 10 ^ 9, false)
					H.equal(sold, "Unknown", `{item.id} can't be bought with chips`)
					continue
				end
				H.equal(item.price > 0, true, `{item.id} price`)
				local found = false
				for _, c in SessionShop.CATEGORIES do
					found = found or c.id == item.category
				end
				H.equal(found, true, `{item.id} category`)
				local inTab = false
				for _, tab in SessionShop.TABS do
					inTab = inTab or table.find(tab.categories, item.category) ~= nil
				end
				H.equal(inTab, true, `{item.id} is on a shop tab`)
				if item.kind == "sips" then
					H.equal((item.sips or 0) > 0, true, `{item.id} chugs`)
					H.equal(
						(item.roundPrice or 0) > item.price,
						true,
						`{item.id} a round costs more than one`
					)
				end
			end
		end)
	end)
end
