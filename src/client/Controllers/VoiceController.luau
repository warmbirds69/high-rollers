--!strict
-- Reports whether Roblox voice chat is available to this player.
-- Uses Roblox's own eligibility check; HIGH ROLLERS never bypasses it.

local Players = game:GetService("Players")
local VoiceChatService = game:GetService("VoiceChatService")

local Value = require(script.Parent.Parent.UI.Core.Value)

export type Status = "checking" | "available" | "unavailable" | "error"

local VoiceController = {}

VoiceController.Status = (Value.new("checking") :: any) :: Value.Value<Status>

function VoiceController.start()
	task.spawn(function()
		local player = Players.LocalPlayer
		local ok, enabled = pcall(function()
			return VoiceChatService:IsVoiceEnabledForUserIdAsync(player.UserId)
		end)
		if not ok then
			VoiceController.Status:set("error")
		elseif enabled then
			VoiceController.Status:set("available")
		else
			VoiceController.Status:set("unavailable")
		end
	end)
end

function VoiceController.describe(status: Status): string
	if status == "available" then
		return "Voice chat is on for you"
	elseif status == "unavailable" then
		return "Voice chat isn't available on this account"
	elseif status == "error" then
		return "Couldn't check voice chat right now"
	end
	return "Checking voice chat..."
end

return VoiceController
