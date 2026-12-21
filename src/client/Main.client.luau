--!strict
-- Client entry point (same in Lounge and Room).

local SettingsController = require(script.Parent.Controllers.SettingsController)
local VoiceController = require(script.Parent.Controllers.VoiceController)
local UIController = require(script.Parent.Controllers.UIController)

SettingsController.start()
VoiceController.start()
UIController.start()
