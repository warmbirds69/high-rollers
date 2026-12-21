--!strict
-- The Lounge is walkable. Makes sure Roblox's movement controls are switched on
-- here, even if a room build was once synced into the Lounge file.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Places = require(ReplicatedStorage.Shared.Config.Places)
local Log = require(ReplicatedStorage.Shared.Util.Log)

local LoungeMovement = {}

function LoungeMovement.start()
	if Places.kindOf(game.PlaceId) ~= "Lounge" then
		return
	end
	task.spawn(function()
		local playerScripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
		local ok, err = pcall(function()
			local module = playerScripts:WaitForChild("PlayerModule", 15)
			if module and module:IsA("ModuleScript") then
				local playerModule = (require :: any)(module)
				playerModule:GetControls():Enable()
			else
				Log.warn("Lounge", "PlayerModule is missing, so movement keys won't work")
			end
		end)
		if not ok then
			Log.warn("Lounge", `could not switch on controls: {err}`)
		end
	end)
end

return LoungeMovement
