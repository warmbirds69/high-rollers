--!strict
-- Room place server entry point.

local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common
local Room = ServerScriptService.Room
local Bootstrap = require(Common.Bootstrap)

local services: { [string]: Bootstrap.Service } = {
	PlayerSettingsService = require(Common.PlayerSettingsService),
	RoomBrowserService = require(Common.RoomBrowserService),
	RoomStateService = require(Room.RoomStateService),
	SeatService = require(Room.SeatService),
}

Bootstrap.run("Room", services, {
	"PlayerSettingsService",
	"RoomBrowserService",
	"RoomStateService",
	"SeatService",
})
