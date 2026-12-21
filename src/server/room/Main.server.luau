--!strict
-- Room place server entry point.

local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common
local Room = ServerScriptService.Room
local Bootstrap = require(Common.Bootstrap)

local services: { [string]: Bootstrap.Service } = {
	ProfileService = require(Common.ProfileService),
	LeaderboardService = require(Common.LeaderboardService),
	PlayerSettingsService = require(Common.PlayerSettingsService),
	CosmeticsService = require(Common.CosmeticsService),
	VoiceService = require(Common.VoiceService),
	RoomBrowserService = require(Common.RoomBrowserService),
	RoomStateService = require(Room.RoomStateService),
	SeatService = require(Room.SeatService),
	ModerationService = require(Room.ModerationService),
	CameraDirector = require(Room.CameraDirector),
}

Bootstrap.run("Room", services, {
	"ProfileService",
	"LeaderboardService",
	"PlayerSettingsService",
	"CosmeticsService",
	"VoiceService",
	"RoomBrowserService",
	"RoomStateService",
	"SeatService",
	"ModerationService",
	"CameraDirector",
})
