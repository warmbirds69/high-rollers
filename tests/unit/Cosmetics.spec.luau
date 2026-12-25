local H = require("./Harness")
local Cosmetics = require("../../src/shared/Config/Cosmetics")
local ProfileSchema = require("../../src/shared/Data/ProfileSchema")

local function stats(overrides)
	local s = {
		memberSince = 1_900_000_000,
		playSeconds = 0,
		visits = 0,
		roomsCreated = 0,
		roomsVisited = 0,
		chipsEarned = 0,
		xp = 0,
		prestige = 0,
	}
	for k, v in overrides or {} do
		s[k] = v
	end
	return s
end

return function()
	H.suite("Cosmetics", function()
		H.test("every kind has its default, unlocked for everyone", function()
			for _, kind in Cosmetics.KINDS do
				local item = Cosmetics.get(Cosmetics.DEFAULT[kind])
				H.equal(item ~= nil, true, `default {kind} exists`)
				H.equal(item.kind, kind, "kind")
				H.equal(Cosmetics.isUnlocked(item, stats(), {}), true, "unlocked")
			end
		end)

		H.test("ids are unique and every item has a colour unless it is 'No title'", function()
			local seen = {}
			for _, kind in Cosmetics.KINDS do
				for _, item in Cosmetics.list(kind) do
					H.equal(seen[item.id], nil, `duplicate {item.id}`)
					seen[item.id] = true
					if item.id ~= Cosmetics.DEFAULT.title then
						H.equal(#item.colors >= 1, true, `{item.id} colour`)
					end
				end
			end
		end)

		H.test("stat unlocks need the full amount", function()
			local gold = Cosmetics.get("border_gold")
			H.equal(Cosmetics.isUnlocked(gold, stats({ roomsCreated = 2 }), {}), false, "2 of 3")
			H.equal(Cosmetics.isUnlocked(gold, stats({ roomsCreated = 3 }), {}), true, "3 of 3")
			H.equal(Cosmetics.progressText(gold, stats({ roomsCreated = 7 })), "3/3", "capped")
		end)

		H.test("Credits items: price, once, then unlocked by owning them", function()
			local ice = Cosmetics.get("border_ice")
			local _, poor = Cosmetics.checkBuy(ice, ice.credits - 1, {})
			H.equal(poor, "TooPoor", "too few")
			local ok, _, price = Cosmetics.checkBuy(ice, ice.credits, {})
			H.equal(ok, true, "enough")
			H.equal(price, ice.credits, "price")
			local _, owned = Cosmetics.checkBuy(ice, 99999, { "border_ice" })
			H.equal(owned, "Owned", "once")
			local _, earned = Cosmetics.checkBuy(Cosmetics.get("border_gold"), 99999, {})
			H.equal(earned, "Unknown", "earned items aren't for sale")
			H.equal(Cosmetics.isUnlocked(ice, stats({ visits = 999 }), {}), false, "not bought")
			H.equal(Cosmetics.isUnlocked(ice, stats(), { "border_ice" }), true, "bought")
			for _, kind in Cosmetics.KINDS do
				H.equal(#Cosmetics.forCredits(kind) > 0, true, `{kind}s for sale`)
				for _, item in Cosmetics.forCredits(kind) do
					H.equal(type(item.tier), "string", `{item.id} tier`)
					H.equal(item.unlock, nil, `{item.id} is only bought`)
				end
			end
		end)

		H.test("hours show as hours", function()
			local ivory = Cosmetics.get("border_ivory")
			H.equal(Cosmetics.progressText(ivory, stats({ playSeconds = 9000 })), "2.5/5 h", "2.5 h")
			H.equal(Cosmetics.requirement(ivory), "Spend 5 hours in the club", "text")
		end)

		H.test("founding member depends on the first visit", function()
			local founding = Cosmetics.get("title_founding")
			H.equal(Cosmetics.isUnlocked(founding, stats({ memberSince = 1_766_000_000 }), {}), true, "early")
			H.equal(Cosmetics.isUnlocked(founding, stats({ memberSince = 1_900_000_000 }), {}), false, "late")
		end)

		H.test("unknown or wrong-kind ids fall back to the default", function()
			H.equal(Cosmetics.resolve("border", "nope").id, Cosmetics.DEFAULT.border, "unknown")
			H.equal(Cosmetics.resolve("border", "title_host").id, Cosmetics.DEFAULT.border, "wrong kind")
			H.equal(Cosmetics.resolve("title", "title_host").id, "title_host", "valid")
		end)

		H.test("profiles keep equipped ids and clean bad ones", function()
			local p =
				ProfileSchema.migrate({ version = 1, cosmetics = { border = "border_gold", title = 5 } }, 100)
			H.equal(p.cosmetics.border, "border_gold", "kept")
			H.equal(p.cosmetics.title, "", "bad type reset")
			local fresh = ProfileSchema.migrate(nil, 100)
			H.equal(fresh.cosmetics.title, "", "new profile")
		end)

		H.test("bought frames are paid back once, and nothing else changes", function()
			local p = ProfileSchema.migrate({
				chips = 340,
				clubItems = { "frame_silver", "border_ice", "frame_diamond", "title_party" },
				economy = { credits = 75, xp = 900 },
				cosmetics = { border = "border_ice", frame = "frame_diamond", title = "title_party" },
			}, 100)
			H.equal(Cosmetics.takeRefunded(p.clubItems), 4250, "both prices")
			H.equal(table.concat(p.clubItems, ","), "border_ice,title_party", "the rest is kept")
			-- Saved, then loaded by the next server.
			local again = ProfileSchema.migrate(p, 200)
			H.equal(Cosmetics.takeRefunded(again.clubItems), 0, "only once")
			H.equal(again.economy.credits, 75, "Credits are the caller's to add")
			H.equal(again.economy.xp, 900, "XP")
			H.equal(again.chips, 340, "chips")
			H.equal(again.cosmetics.border, "border_ice", "border still on")
			H.equal(again.cosmetics.title, "title_party", "title still on")
		end)

		H.test("no refunded item is still in the game", function()
			for id in Cosmetics.REFUNDED do
				H.equal(Cosmetics.get(id), nil, id)
			end
		end)

		H.test("shop items: owned ids once, worn ids kept (pass items are never in owned)", function()
			local p = ProfileSchema.migrate({
				keepsakes = {
					owned = { "aura_golddust", "aura_golddust", 7, "nameplate_gold" },
					worn = { aura = "aura_golddust", nameplate = "nameplate_vip", seat = 4 },
				},
			}, 100)
			H.equal(#p.keepsakes.owned, 2, "deduped, bad type dropped")
			H.equal(p.keepsakes.worn.aura, "aura_golddust", "owned worn kept")
			H.equal(p.keepsakes.worn.nameplate, "nameplate_vip", "pass item kept")
			H.equal(p.keepsakes.worn.seat, nil, "bad type dropped")
		end)
	end)
end
