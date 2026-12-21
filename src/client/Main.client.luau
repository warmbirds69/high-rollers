--!strict
-- Client entry point (same in Lounge and Room).

local SettingsController = require(script.Parent.Controllers.SettingsController)
local VoiceController = require(script.Parent.Controllers.VoiceController)
local UIController = require(script.Parent.Controllers.UIController)
local RoomController = require(script.Parent.Controllers.RoomController)
local LoungeController = require(script.Parent.Controllers.LoungeController)
local PlayerPicker = require(script.Parent.Controllers.PlayerPicker)

SettingsController.start()
VoiceController.start()
UIController.start()
RoomController.start() -- does nothing outside a room server
PlayerPicker.start()
task.spawn(LoungeController.start) -- does nothing in a room server
