--!strict
-- Club economy (M10, Shared/Economy/EconomyRules): saved Credits, XP, levels, career
-- ranks and Prestige, the Daily Vault streak, the daily first-room-visit bonus and the
-- House Allowance. Runs in both places. Everything is stored in profile.economy (the
-- profile is session-locked, so daily limits hold across servers) and shown to the
-- owner through Player attributes:
--   HR_Credits, HR_XP, HR_Prestige        (everyone can see level and rank)
--   HR_VaultStreak, HR_VaultDay           (the vault panel)
-- Credits only come from the fixed rewards here and are only spent in the Credits shop
-- (CosmeticsService). Studio tests start with EconomyRules.STUDIO_CREDITS, never saved
-- (ProfileService puts the real wallet back into every Studio save).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local EconomyRules = require(ReplicatedStorage.Shared.Economy.EconomyRules)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ProfileService = require(script.Parent.ProfileService)

local EconomyService = {}

-- Notices wait until the loading screen has gone (it stays at least 6 s).
local ARRIVAL_NOTICE_DELAY = 8

local function publish(player: Player, profile: ProfileSchema.Profile)
	local e = profile.economy
	player:SetAttribute("HR_Credits", e.credits)
	player:SetAttribute("HR_XP", e.xp)
	player:SetAttribute("HR_Prestige", e.prestige)
	player:SetAttribute("HR_VaultStreak", e.vault.streak)
	player:SetAttribute("HR_VaultDay", e.vault.lastDay)
end

local function notify(player: Player, text: string, delay: number?)
	if delay then
		task.delay(delay, function()
			if player.Parent then
				NetServer.fire("Economy_Notice", player, text)
			end
		end)
	else
		NetServer.fire("Economy_Notice", player, text)
	end
end

local function credit(profile: ProfileSchema.Profile, amount: number)
	profile.economy.credits += math.max(0, math.floor(amount))
end

-- Takes Credits for a purchase. false (and nothing taken) if the balance is short.
function EconomyService.spendCredits(player: Player, amount: number): boolean
	local profile = ProfileService.get(player)
	if not profile or amount < 0 or profile.economy.credits < amount then
		return false
	end
	profile.economy.credits -= amount
	publish(player, profile)
	return true
end

-- Gives Credits back when what they paid for didn't go through.
function EconomyService.refundCredits(player: Player, amount: number)
	local profile = ProfileService.get(player)
	if profile then
		credit(profile, amount)
		publish(player, profile)
	end
end

-- Adds XP; announces level-ups, new ranks and Prestige milestones.
function EconomyService.addXp(player: Player, amount: number, delay: number?)
	local profile = ProfileService.get(player)
	if not profile or amount <= 0 then
		return
	end
	local e = profile.economy
	local before = EconomyRules.levelOf(e.xp)
	e.xp += math.floor(amount)
	local after = EconomyRules.levelOf(e.xp)
	if after > before then
		local prestige = EconomyRules.prestigeBetween(before, after)
		e.prestige += prestige
		local oldRank = EconomyRules.rankOf(before)
		local newRank = EconomyRules.rankOf(after)
		local text = `Level up! You're now level {after}.`
		if newRank.name ~= oldRank.name then
			text = `Level {after}! New rank: {newRank.name}.`
		end
		if prestige > 0 then
			text ..= ` +{prestige} Prestige.`
		end
		notify(player, text, delay)
		Log.info("Economy", `{player.Name} level {before} -> {after}`)
	end
	publish(player, profile)
end

-- Daily first room visit (called by the room place when a profile loads there).
function EconomyService.roomVisit(player: Player)
	local profile = ProfileService.get(player)
	if not profile then
		return
	end
	local now = os.time()
	if not EconomyRules.roomVisitDue(profile.economy.roomBonusDay, now) then
		return
	end
	profile.economy.roomBonusDay = EconomyRules.dayOf(now)
	credit(profile, EconomyRules.ROOM_VISIT_REWARD)
	publish(player, profile)
	notify(
		player,
		`First room of the day: +{EconomyRules.ROOM_VISIT_REWARD} Credits.`,
		ARRIVAL_NOTICE_DELAY + 1
	)
	EconomyService.addXp(player, EconomyRules.ROOM_VISIT_XP, ARRIVAL_NOTICE_DELAY + 2)
end

-- Pays back Credits items that are no longer in the game. They leave the profile in the same
-- save as the Credits arrive, so it pays once.
local function applyRefund(player: Player, profile: ProfileSchema.Profile)
	local refund = Cosmetics.takeRefunded(profile.clubItems)
	if refund > 0 then
		credit(profile, refund)
		notify(
			player,
			`Profile frames are gone, so you got your {EconomyRules.format(refund)} Credits back.`,
			ARRIVAL_NOTICE_DELAY
		)
		Log.info("Economy", `{player.Name} refunded {refund} Credits for profile frames`)
	end
end

local function applyAllowance(player: Player, profile: ProfileSchema.Profile)
	local now = os.time()
	local top = EconomyRules.allowance(profile.economy.credits, profile.economy.allowanceAt, now)
	if top > 0 then
		profile.economy.allowanceAt = now
		credit(profile, top)
		notify(
			player,
			`House Allowance: your Credits were topped back up to {EconomyRules.ALLOWANCE_TO}.`,
			ARRIVAL_NOTICE_DELAY
		)
		Log.info("Economy", `{player.Name} house allowance +{top}`)
	end
end

-- Fixed reward for finishing a table game (Credits + XP), with a notice.
function EconomyService.gameReward(player: Player, game: string, won: boolean, solo: boolean)
	local profile = ProfileService.get(player)
	if not profile then
		return
	end
	local e = profile.economy
	local today = EconomyRules.dayOf(os.time())
	if e.soloDay ~= today then
		e.soloDay = today
		e.soloPaid = 0
	end
	local credits = EconomyRules.gameCredits(won, solo, e.soloPaid)
	if solo and credits > 0 then
		e.soloPaid += 1
	end
	credit(profile, credits)
	publish(player, profile)
	local text = if won then `You won {game}!` else `{game} finished.`
	if credits > 0 then
		text ..= ` +{credits} Credits.`
	elseif solo then
		text ..= " Solo Credits are used up for today (XP still counts)."
	end
	notify(player, text)
	EconomyService.addXp(
		player,
		EconomyRules.GAME_FINISH_XP + (if won then EconomyRules.GAME_WIN_XP else 0),
		1.5
	)
end

type ClaimResult = { ok: boolean, message: string?, credits: number?, day: number? }

local function claimVault(player: Player): ClaimResult
	local profile = ProfileService.get(player)
	if not profile then
		return { ok = false, message = "Your profile is still loading." }
	end
	local now = os.time()
	local day = EconomyRules.nextVaultDay(profile.economy.vault, now)
	local paid, vault = EconomyRules.claimVault(profile.economy.vault, now)
	if not paid then
		return { ok = false, message = "You've already opened today's vault. Come back tomorrow." }
	end
	profile.economy.vault = vault
	credit(profile, paid)
	publish(player, profile)
	EconomyService.addXp(player, EconomyRules.VAULT_XP)
	Log.info("Economy", `{player.Name} vault day {day} +{paid} (streak {vault.streak})`)
	return { ok = true, credits = paid, day = day }
end

function EconomyService.init()
	NetServer.handle("Economy_ClaimVault", claimVault)
end

function EconomyService.start()
	ProfileService.Loaded:Connect(function(player, profile)
		if RunService:IsStudio() then
			profile.economy.credits = EconomyRules.STUDIO_CREDITS
		end
		applyRefund(player, profile) -- first: the allowance depends on the balance
		applyAllowance(player, profile)
		publish(player, profile)
		if EconomyRules.canClaimVault(profile.economy.vault, os.time()) then
			notify(player, "Your Daily Vault is ready to open.", ARRIVAL_NOTICE_DELAY + 3)
		end
	end)
end

return EconomyService
