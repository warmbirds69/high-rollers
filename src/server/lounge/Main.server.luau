--!strict
-- Lounge place server entry point.

local ServerScriptService = game:GetService("ServerScriptService")

local Common = ServerScriptService.Common
local Bootstrap = require(Common.Bootstrap)

local services: { [string]: Bootstrap.Service } = {
	PlayerSettingsService = require(Common.PlayerSettingsService),
}

Bootstrap.run("Lounge", services, {
	"PlayerSettingsService",
})
