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
	PassService = require(Common.PassService),
	CosmeticsService = require(Common.CosmeticsService),
	EconomyService = require(Common.EconomyService),
	PictureService = require(Common.PictureService),
	CardPictures = require(Common.CardPictures),
	BoardService = require(Common.BoardService),
	VoiceService = require(Common.VoiceService),
	RoomBrowserService = require(Common.RoomBrowserService),
	RoomService = require(Common.RoomService),
	MenuService = require(Lounge.MenuService),
	LoungeShop = require(Lounge.LoungeShop) :: Bootstrap.Service,
}

Bootstrap.run("Lounge", services, {
	"ProfileService",
	"LeaderboardService",
	"PlayerSettingsService",
	"PassService",
	"CosmeticsService",
	"EconomyService",
	"PictureService",
	"CardPictures",
	"BoardService",
	"VoiceService",
	"RoomBrowserService",
	"RoomService",
	"MenuService",
	"LoungeShop",
})
