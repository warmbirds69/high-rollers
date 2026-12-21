--!strict
-- Lounge place server entry point.

local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common
local Lounge = ServerScriptService.Lounge
local Bootstrap = require(Common.Bootstrap)

local services: { [string]: Bootstrap.Service } = {
	ProfileService = require(Common.ProfileService),
	PlayerSettingsService = require(Common.PlayerSettingsService),
	VoiceService = require(Common.VoiceService),
	RoomBrowserService = require(Common.RoomBrowserService),
	RoomService = require(Lounge.RoomService),
}

Bootstrap.run("Lounge", services, {
	"ProfileService",
	"PlayerSettingsService",
	"VoiceService",
	"RoomBrowserService",
	"RoomService",
})
