local H = require("./Harness")
local ProfileSchema = require("../../src/shared/Data/ProfileSchema")
local SessionLock = require("../../src/shared/Data/SessionLock")
local Limits = require("../../src/shared/Config/Limits")

local NOW = 1_800_000_000

return function()
	H.suite("ProfileSchema", function()
		H.test("a new player gets a fresh current profile", function()
			local profile = ProfileSchema.migrate(nil, NOW)
			assert(profile, "profile")
			H.equal(profile.version, ProfileSchema.VERSION, "version")
			H.equal(profile.createdAt, NOW, "createdAt")
			H.equal(profile.settings.uiScale, 1, "uiScale")
		end)

		H.test("broken fields fall back to safe values and unknown keys are dropped", function()
			local profile = ProfileSchema.migrate({
				version = 1,
				createdAt = "yesterday",
				visits = -4,
				playSeconds = 0 / 0,
				roomsCreated = 3.7,
				settings = { uiScale = 3, reducedMotion = "yes", potatoMode = 1 },
				hacked = true,
			}, NOW)
			assert(profile, "profile")
			H.equal(profile.createdAt, NOW, "createdAt")
			H.equal(profile.visits, 0, "visits")
			H.equal(profile.playSeconds, 0, "NaN playSeconds")
			H.equal(profile.roomsCreated, 3, "floored")
			H.equal(profile.settings.uiScale, 1, "invalid uiScale")
			H.equal(profile.settings.reducedMotion, false, "invalid reducedMotion")
			H.equal(profile.settings.potatoMode, false, "invalid potatoMode")
			H.equal((profile :: any).hacked, nil, "unknown key")
		end)

		H.test("valid saved data is kept", function()
			local profile = ProfileSchema.migrate({
				version = 1,
				createdAt = NOW - 100,
				lastSeenAt = NOW - 50,
				visits = 4,
				playSeconds = 3600,
				roomsCreated = 2,
				roomsVisited = 9,
				settings = { uiScale = 1.25, reducedMotion = true, potatoMode = true },
			}, NOW)
			assert(profile, "profile")
			H.equal(profile.createdAt, NOW - 100, "createdAt")
			H.equal(profile.visits, 4, "visits")
			H.equal(profile.roomsVisited, 9, "roomsVisited")
			H.equal(profile.settings.uiScale, 1.25, "uiScale")
			H.equal(profile.settings.reducedMotion, true, "reducedMotion")
			H.equal(profile.settings.potatoMode, true, "potatoMode")
			H.equal(profile.chipsEarned, 0, "chipsEarned defaults to 0 for older saves")
			H.equal(profile.economy.credits, 0, "credits default")
			H.equal(profile.economy.vault.lastDay, 0, "vault default")
		end)

		H.test("saves from before chips were kept start with the welcome chips, once", function()
			local old = ProfileSchema.migrate({ version = 1, chipsEarned = 900 }, 100)
			H.equal(old.chips, ProfileSchema.START_CHIPS, "welcome chips")
			H.equal(ProfileSchema.migrate(nil, 100).chips, ProfileSchema.START_CHIPS, "new player")
			H.equal(ProfileSchema.migrate({ version = 1, chips = 0 }, 100).chips, 0, "spent stays spent")
		end)

		H.test("chip limits and Credits items are kept and cleaned", function()
			local p = ProfileSchema.migrate({
				chipPay = { windowStart = 50, earned = 300, hostEarned = -4, soloPrizes = { 9, "x", 12 } },
				clubItems = { "border_ice", "border_ice", 4 },
			}, 100)
			H.equal(p.chipPay.earned, 300, "earned")
			H.equal(p.chipPay.hostEarned, 0, "bad number reset")
			H.equal(#p.chipPay.soloPrizes, 2, "prizes")
			H.equal(#p.clubItems, 1, "deduped")
		end)

		H.test("the picture on a player's cards is kept, and a broken one dropped", function()
			local function saved(value: any): number
				return ProfileSchema.migrate({ keepsakes = { cardPicture = value } }, NOW).keepsakes.cardPicture
			end
			H.equal(saved(123456789012), 123456789012, "kept")
			H.equal(saved("cat"), 0, "not a number")
			H.equal(saved(nil), 0, "none")
			H.equal(ProfileSchema.migrate(nil, NOW).keepsakes.cardPicture, 0, "new player")
		end)

		H.test("unused emote plays come back as chips, once", function()
			local old =
				{ version = 1, chips = 100, emotePlays = { reaction_hearts = 3, reaction_sick = 2, x = "2" } }
			local p = ProfileSchema.migrate(old, 100)
			H.equal(p.chips, 140, "5 plays at 8 chips")
			H.equal(ProfileSchema.migrate(p, 200).chips, 140, "not again")
		end)

		H.test("formatCount adds thousands commas", function()
			H.equal(ProfileSchema.formatCount(0), "0", "0")
			H.equal(ProfileSchema.formatCount(950), "950", "950")
			H.equal(ProfileSchema.formatCount(1000), "1,000", "1000")
			H.equal(ProfileSchema.formatCount(1234567), "1,234,567", "1234567")
		end)

		H.test("data from a newer game version is refused, never overwritten", function()
			local profile, reason = ProfileSchema.migrate({ version = ProfileSchema.VERSION + 1 }, NOW)
			H.equal(profile, nil, "profile")
			H.equal(reason, "newer", "reason")
		end)

		H.test("teleporting between places is not a new visit", function()
			local profile = ProfileSchema.new(NOW)
			ProfileSchema.onJoin(profile, NOW)
			H.equal(profile.visits, 1, "first visit")
			ProfileSchema.onJoin(profile, NOW + 60)
			H.equal(profile.visits, 1, "teleport a minute later")
			ProfileSchema.onJoin(profile, NOW + 60 + ProfileSchema.VISIT_GAP_SECONDS)
			H.equal(profile.visits, 2, "back after a long break")
		end)

		H.test("saved UI scales match the options the settings panel offers", function()
			for _, scale in Limits.Settings.UiScaleOptions do
				H.equal(ProfileSchema.isUiScale(scale), true, `option {scale}`)
			end
			H.equal(ProfileSchema.isUiScale(2), false, "not an option")
		end)

		H.test("playtime reads naturally", function()
			H.equal(ProfileSchema.formatPlaytime(20), "under a minute", "seconds")
			H.equal(ProfileSchema.formatPlaytime(45 * 60), "45m", "minutes")
			H.equal(ProfileSchema.formatPlaytime(3 * 3600 + 20 * 60), "3h 20m", "hours")
			H.equal(ProfileSchema.formatPlaytime(2 * 3600), "2h", "whole hours")
		end)
	end)

	H.suite("SessionLock", function()
		H.test("free, own and stale locks are taken", function()
			H.equal(SessionLock.decide(nil, "A", NOW, 0), "take", "free")
			H.equal(SessionLock.decide(SessionLock.make("A", 1, NOW - 5), "A", NOW, 0), "take", "own")
			local stale = SessionLock.make("B", 1, NOW - SessionLock.STALE_SECONDS)
			H.equal(SessionLock.decide(stale, "A", NOW, 0), "take", "stale")
		end)

		H.test("a fresh lock from another server is waited for, then taken over", function()
			local held = SessionLock.make("B", 1, NOW - 5)
			H.equal(SessionLock.decide(held, "A", NOW, 0), "wait", "fresh")
			H.equal(
				SessionLock.decide(held, "A", NOW, SessionLock.HANDOFF_WAIT),
				"take",
				"after handoff wait"
			)
		end)

		H.test("a server that lost its lock never saves", function()
			H.equal(SessionLock.canSave(SessionLock.make("A", 1, NOW), "A"), true, "own")
			H.equal(SessionLock.canSave(SessionLock.make("B", 1, NOW), "A"), false, "taken over")
			H.equal(SessionLock.canSave(nil, "A"), false, "released")
		end)
	end)
end
