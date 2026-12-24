--!strict
-- Table Chips in this room server (Shared/Room/ChipRules). The balance is saved in the
-- player's profile (profile.chips) and follows them to every server; the profile's session
-- lock means only one server can change it at a time.
-- Each balance is shown to everyone as the Player attribute HR_Chips (for the chip
-- towers and the header pill). Chips only come from the fixed rewards below and only
-- leave through the chip shop (SessionShopService); nothing stakes them on an outcome.
--
-- Studio tests start with ChipRules.STUDIO_START chips, which are never saved
-- (ProfileService puts the real wallet back into every Studio save).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ProfileService = require(script.Parent.Parent.Common.ProfileService)
local EconomyService = require(script.Parent.Parent.Common.EconomyService)
local EconomyRules = require(ReplicatedStorage.Shared.Economy.EconomyRules)
local RoomStateService = require(script.Parent.RoomStateService)
local CameraDirector = require(script.Parent.CameraDirector)

local ChipService = {}

local function publish(player: Player, profile: ProfileSchema.Profile)
	player:SetAttribute("HR_Chips", profile.chips)
end

-- 0 while the player's profile is still loading.
function ChipService.balance(player: Player): number
	local profile = ProfileService.get(player)
	return if profile then profile.chips else 0
end

-- Adds a fixed reward (already capped by the caller). If the profile is still loading,
-- the chips arrive as soon as it has.
function ChipService.give(player: Player, amount: number, reason: string)
	if amount <= 0 then
		return
	end
	task.spawn(ProfileService.update, player, function(profile: ProfileSchema.Profile)
		profile.chips += amount
		profile.chipsEarned += amount -- all-time chips on the profile card
		publish(player, profile)
		Log.info("Chips", `{player.Name} +{amount} ({reason}) = {profile.chips}`)
	end)
end

-- Takes chips for a shop purchase. false (and nothing taken) if the balance is short.
function ChipService.spend(player: Player, amount: number): boolean
	local profile = ProfileService.get(player)
	if not profile or amount < 0 or profile.chips < amount then
		return false
	end
	profile.chips -= amount
	publish(player, profile)
	return true
end

-- True if someone playing alone can still be paid a House Prize this hour (and counts it).
function ChipService.takeSoloPrize(player: Player): boolean
	local profile = ProfileService.get(player)
	return profile ~= nil and ChipRules.takeSoloPrize(profile.chipPay.soloPrizes, os.time())
end

local function atTable(player: Player): boolean
	local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	return spot ~= nil and spot.kind == "table"
end

local function onLoaded(player: Player, profile: ProfileSchema.Profile)
	if RunService:IsStudio() then
		profile.chips = ChipRules.STUDIO_START -- so every shop item can be tried
	end
	publish(player, profile)
end

local function payTimeRewards()
	local now = os.time()
	for _, player in Players:GetPlayers() do
		local profile = ProfileService.get(player)
		if profile then
			local active = CameraDirector.secondsSinceActive(player.UserId) <= ChipRules.TICK_SECONDS
			local reward = ChipRules.tickReward(atTable(player), active)
			local granted = ChipRules.grant(profile.chipPay, reward, now, "time")
			ChipService.give(player, granted, "time")
			-- Club XP for time in the room (more at the table).
			EconomyService.addXp(
				player,
				if atTable(player) then EconomyRules.TICK_XP_SEATED else EconomyRules.TICK_XP
			)
		end
	end
end

local function payHost()
	if #Players:GetPlayers() < 2 then
		return
	end
	local host = Players:GetPlayerByUserId(RoomStateService.hostUserId())
	local profile = host and ProfileService.get(host)
	if host and profile then
		local granted = ChipRules.grant(profile.chipPay, ChipRules.HOST_BONUS, os.time(), "host")
		ChipService.give(host, granted, "hosting")
	end
end

function ChipService.init()
	ProfileService.Loaded:Connect(onLoaded)
end

function ChipService.start()
	task.spawn(function()
		while true do
			task.wait(ChipRules.TICK_SECONDS)
			payTimeRewards()
		end
	end)
	task.spawn(function()
		while true do
			task.wait(ChipRules.HOST_EVERY)
			payHost()
		end
	end)
end

return ChipService
