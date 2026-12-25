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
	PassService = require(Common.PassService),
	CosmeticsService = require(Common.CosmeticsService),
	EconomyService = require(Common.EconomyService),
	PictureService = require(Common.PictureService),
	BoardService = require(Common.BoardService),
	VoiceService = require(Common.VoiceService),
	RoomBrowserService = require(Common.RoomBrowserService),
	RoomService = require(Common.RoomService),
	RoomStateService = require(Room.RoomStateService),
	SeatService = require(Room.SeatService),
	ModerationService = require(Room.ModerationService),
	ChatPictures = require(Room.ChatPictures),
	CardPictures = require(Common.CardPictures),
	CameraDirector = require(Room.CameraDirector),
	ChipService = require(Room.ChipService),
	SessionShopService = require(Room.SessionShopService),
	FinalRound = require(Room.FinalRound) :: Bootstrap.Service,
	TableStreak = require(Room.TableStreak) :: Bootstrap.Service,
	JokerService = require(Room.JokerService),
	HandsOffService = require(Room.HandsOffService),
	MeltdownService = require(Room.MeltdownService),
	DealersRunService = require(Room.DealersRunService),
	MapSwitch = require(Room.MapSwitch) :: Bootstrap.Service,
	GameService = require(Room.GameService) :: Bootstrap.Service,
	DealerService = require(Room.DealerService),
}

Bootstrap.run("Room", services, {
	"ProfileService",
	"LeaderboardService",
	"PlayerSettingsService",
	"PassService",
	"CosmeticsService",
	"EconomyService",
	"PictureService",
	"BoardService",
	"VoiceService",
	"RoomBrowserService",
	"RoomService",
	"RoomStateService",
	"SeatService",
	"ModerationService",
	"ChatPictures",
	"CardPictures",
	"CameraDirector",
	"ChipService",
	"SessionShopService",
	"FinalRound",
	"TableStreak",
	"JokerService",
	"HandsOffService",
	"MeltdownService",
	"DealersRunService",
	"MapSwitch",
	"GameService",
	"DealerService",
})
