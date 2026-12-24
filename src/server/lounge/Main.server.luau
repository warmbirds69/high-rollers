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
	EconomyService = require(Common.EconomyService),
	BoardService = require(Common.BoardService),
	VoiceService = require(Common.VoiceService),
	RoomBrowserService = require(Common.RoomBrowserService),
	RoomService = require(Common.RoomService),
	MenuService = require(Lounge.MenuService),
}

Bootstrap.run("Lounge", services, {
	"ProfileService",
	"LeaderboardService",
	"PlayerSettingsService",
	"CosmeticsService",
	"EconomyService",
	"BoardService",
	"VoiceService",
	"RoomBrowserService",
	"RoomService",
	"MenuService",
})
