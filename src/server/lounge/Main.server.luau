--!strict
-- Lounge place server entry point.

local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common
local Lounge = ServerScriptService.Lounge
local Bootstrap = require(Common.Bootstrap)

local services: { [string]: Bootstrap.Service } = {
	ProfileService = require(Common.ProfileService),
	LeaderboardService = require(Common.LeaderboardService),
	PlayerSettingsService = require(Common.PlayerSettingsService),
	CosmeticsService = require(Common.CosmeticsService),
	VoiceService = require(Common.VoiceService),
	RoomBrowserService = require(Common.RoomBrowserService),
	RoomService = require(Lounge.RoomService),
	LoungeScreenService = require(Lounge.LoungeScreenService),
	LoungeMovementService = require(Lounge.LoungeMovementService),
}

Bootstrap.run("Lounge", services, {
	"ProfileService",
	"LeaderboardService",
	"PlayerSettingsService",
	"CosmeticsService",
	"VoiceService",
	"RoomBrowserService",
	"RoomService",
	"LoungeScreenService",
	"LoungeMovementService",
})
