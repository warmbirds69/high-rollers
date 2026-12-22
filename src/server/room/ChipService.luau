--!strict
-- Table Chips balances for this room server (Shared/Room/ChipRules).
-- Balances live in memory only: they are never saved and end when the player leaves.
-- Each balance is shown to everyone as the Player attribute HR_Chips (for the chip
-- towers and the header pill). Chips only come from the fixed rewards below and only
-- leave through the chip shop (SessionShopService); nothing stakes them on an outcome.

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

local STUDIO_GRANT = "studio test start"
-- Room-wide Table Chips are switched off (ayds 2026-12-22): chips now exist only inside
-- card games. This service still runs the 2-minute time ticks for club XP.
local TABLE_CHIPS_ENABLED = false

local balances: { [Player]: number } = {}
local earners: { [Player]: ChipRules.Earner } = {}

local function publish(player: Player)
	player:SetAttribute("HR_Chips", balances[player] or 0)
end

function ChipService.balance(player: Player): number
	return balances[player] or 0
end

-- Adds a fixed reward (already capped by the caller). Returns the new balance.
function ChipService.give(player: Player, amount: number, reason: string): number
	if not TABLE_CHIPS_ENABLED or amount <= 0 or not balances[player] then
		return ChipService.balance(player)
	end
	balances[player] += amount
	publish(player)
	Log.info("Chips", `{player.Name} +{amount} ({reason}) = {balances[player]}`)
	-- All-time chips on the profile card. The Studio test grant is not counted.
	if reason ~= STUDIO_GRANT then
		task.spawn(ProfileService.update, player, function(profile: ProfileSchema.Profile)
			profile.chipsEarned += amount
		end)
	end
	return balances[player]
end

-- Takes chips for a shop purchase. false (and nothing taken) if the balance is short.
function ChipService.spend(player: Player, amount: number): boolean
	local balance = balances[player]
	if not balance or amount < 0 or balance < amount then
		return false
	end
	balances[player] = balance - amount
	publish(player)
	return true
end

local function atTable(player: Player): boolean
	local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	return spot ~= nil and spot.kind == "table"
end

local function onJoin(player: Player)
	balances[player] = 0
	earners[player] = ChipRules.newEarner(os.clock())
	-- Studio test sessions start rich so every shop item can be tried. Never in the live game.
	if RunService:IsStudio() then
		ChipService.give(player, ChipRules.STUDIO_START, STUDIO_GRANT)
	else
		ChipService.give(player, ChipRules.START, "arrival")
	end
end

local function payTimeRewards()
	local now = os.clock()
	for player, earner in earners do
		if player.Parent then
			local active = CameraDirector.secondsSinceActive(player.UserId) <= ChipRules.TICK_SECONDS
			local reward = ChipRules.tickReward(atTable(player), active)
			local granted = ChipRules.grant(earner, reward, now, "time")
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
	local earner = host and earners[host]
	if host and earner then
		local granted = ChipRules.grant(earner, ChipRules.HOST_BONUS, os.clock(), "host")
		ChipService.give(host, granted, "hosting")
	end
end

function ChipService.init()
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		balances[player] = nil
		earners[player] = nil
	end)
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
