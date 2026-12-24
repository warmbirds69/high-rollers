--!strict
-- Client side of player settings. The server owns the values (Player attributes);
-- this module only sends change requests and reports the accepted values.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

export type Settings = {
	uiScale: number,
	reducedMotion: boolean,
	followSpeakers: boolean,
	roomSound: boolean,
	potatoMode: boolean,
}

local SettingsController = {}

-- Fired with the settings each time the server accepts an update.
SettingsController.Accepted = Signal.new() :: Signal.Signal<Settings>

function SettingsController.current(): Settings
	local player = Players.LocalPlayer
	local scale = player:GetAttribute("HR_UiScale")
	local reduced = player:GetAttribute("HR_ReducedMotion")
	return {
		uiScale = if type(scale) == "number" then scale else 1,
		reducedMotion = reduced == true,
		followSpeakers = player:GetAttribute("HR_FollowSpeakers") ~= false,
		roomSound = player:GetAttribute("HR_RoomSound") ~= false,
		potatoMode = player:GetAttribute("HR_PotatoMode") == true,
	}
end

function SettingsController.request(settings: Settings)
	NetClient.fire("Settings_Update", settings)
end

function SettingsController.start()
	NetClient.on("Settings_Changed", function(settings: Settings)
		SettingsController.Accepted:Fire(settings)
	end)
end

return SettingsController
