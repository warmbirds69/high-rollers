--!strict
-- Client entry point (same in Lounge and Room).

local SettingsController = require(script.Parent.Controllers.SettingsController)
local GraphicsController = require(script.Parent.Controllers.GraphicsController)
local VoiceController = require(script.Parent.Controllers.VoiceController)
local UIController = require(script.Parent.Controllers.UIController)
local RoomController = require(script.Parent.Controllers.RoomController)
local LoungeController = require(script.Parent.Controllers.LoungeController)
local PlayerPicker = require(script.Parent.Controllers.PlayerPicker)
local ShopEffects = require(script.Parent.Controllers.ShopEffects)
local Drinks = require(script.Parent.Controllers.Drinks)
local LoungeMovement = require(script.Parent.Controllers.LoungeMovement)

SettingsController.start()
GraphicsController.start() -- Settings > "Potato mode"
VoiceController.start()
UIController.start()
RoomController.start() -- does nothing outside a room server
PlayerPicker.start()
ShopEffects.start() -- shop nameplates, auras and reactions (keepsakes show in the Lounge too)
Drinks.start() -- mocktail glasses and the Toast
LoungeMovement.start() -- walking on, Lounge only
task.spawn(LoungeController.start) -- does nothing in a room server
