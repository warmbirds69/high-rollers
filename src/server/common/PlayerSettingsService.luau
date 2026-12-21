--!strict
-- Holds each player's UI preferences for the session.
-- Milestone 5 moves these into the persistent profile; the remote contract stays the same.
--
-- State lives in Player attributes so it replicates to the owning client:
--   HR_UiScale (number), HR_ReducedMotion (boolean)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)

local PlayerSettingsService = {}

export type Settings = { uiScale: number, reducedMotion: boolean }

local DEFAULTS: Settings = { uiScale = 1, reducedMotion = false }

local function apply(player: Player, settings: Settings)
	player:SetAttribute("HR_UiScale", settings.uiScale)
	player:SetAttribute("HR_ReducedMotion", settings.reducedMotion)
end

function PlayerSettingsService.get(player: Player): Settings
	local scale = player:GetAttribute("HR_UiScale")
	local reduced = player:GetAttribute("HR_ReducedMotion")
	return {
		uiScale = if type(scale) == "number" then scale else DEFAULTS.uiScale,
		reducedMotion = if type(reduced) == "boolean" then reduced else DEFAULTS.reducedMotion,
	}
end

function PlayerSettingsService.init()
	NetServer.on("Settings_Update", function(player: Player, settings: Settings)
		-- Shape and values were validated by NetServer against Definitions.
		apply(player, settings)
		NetServer.fire("Settings_Changed", player, PlayerSettingsService.get(player))
	end)
end

function PlayerSettingsService.start()
	local function onPlayer(player: Player)
		apply(player, DEFAULTS)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return PlayerSettingsService
