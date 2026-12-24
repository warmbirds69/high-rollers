--!strict
-- Each player's UI preferences, saved in their profile (ProfileService).
--
-- State lives in Player attributes so it replicates to the owning client:
--   HR_UiScale (number), HR_ReducedMotion (boolean)
-- Defaults apply straight away on join; the saved values replace them once the
-- profile has loaded, so the UI never waits on the DataStore.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local ProfileService = require(script.Parent.ProfileService)

local PlayerSettingsService = {}

export type Settings = ProfileSchema.Settings

local function apply(player: Player, settings: Settings)
	player:SetAttribute("HR_UiScale", settings.uiScale)
	player:SetAttribute("HR_ReducedMotion", settings.reducedMotion)
	player:SetAttribute("HR_FollowSpeakers", settings.followSpeakers)
	player:SetAttribute("HR_RoomSound", settings.roomSound)
	player:SetAttribute("HR_PotatoMode", settings.potatoMode)
end

function PlayerSettingsService.get(player: Player): Settings
	local defaults = ProfileSchema.defaultSettings()
	local scale = player:GetAttribute("HR_UiScale")
	local reduced = player:GetAttribute("HR_ReducedMotion")
	local follow = player:GetAttribute("HR_FollowSpeakers")
	local sound = player:GetAttribute("HR_RoomSound")
	local potato = player:GetAttribute("HR_PotatoMode")
	return {
		uiScale = if type(scale) == "number" then scale else defaults.uiScale,
		reducedMotion = if type(reduced) == "boolean" then reduced else defaults.reducedMotion,
		followSpeakers = if type(follow) == "boolean" then follow else defaults.followSpeakers,
		roomSound = if type(sound) == "boolean" then sound else defaults.roomSound,
		potatoMode = if type(potato) == "boolean" then potato else defaults.potatoMode,
	}
end

function PlayerSettingsService.init()
	NetServer.on("Settings_Update", function(player: Player, settings: Settings)
		-- Shape and values were validated by NetServer against Definitions.
		local clean = {
			uiScale = settings.uiScale,
			reducedMotion = settings.reducedMotion,
			followSpeakers = settings.followSpeakers,
			roomSound = settings.roomSound,
			potatoMode = settings.potatoMode,
		}
		apply(player, clean)
		NetServer.fire("Settings_Changed", player, PlayerSettingsService.get(player))
		task.spawn(ProfileService.update, player, function(profile)
			profile.settings = clean
		end)
	end)
end

function PlayerSettingsService.start()
	local function onPlayer(player: Player)
		apply(player, ProfileSchema.defaultSettings())
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	ProfileService.Loaded:Connect(function(player: Player, profile: ProfileSchema.Profile)
		apply(player, profile.settings)
		NetServer.fire("Settings_Changed", player, PlayerSettingsService.get(player))
	end)
end

return PlayerSettingsService
