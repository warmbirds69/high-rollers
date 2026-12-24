--!strict
-- Host tools in a room: mute/unmute chat, mute/unmute voice, move to the audience,
-- remove from the room. Every request is checked on the server (HostActions.check).
--
--   Chat mute  : TextChatService's own permission, TextSource.CanSend = false.
--   Voice mute : VoiceService (nobody in the room can hear the player).
--   Mod        : Player attribute HR_Mod, for this server only (they can pick the game).
--   Remove     : back to the Lounge, and kept out of this room until it closes.
--
-- Mute state is shown to everyone through Player attributes HR_ChatMuted and
-- HR_VoiceMuted; the target also gets a notice (Moderation_Notice).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local HostActions = require(ReplicatedStorage.Shared.Room.HostActions)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Teleporter = require(script.Parent.Parent.Common.Teleporter)
local VoiceService = require(script.Parent.Parent.Common.VoiceService)
local RoomStateService = require(script.Parent.RoomStateService)
local SeatService = require(script.Parent.SeatService)

local ModerationService = {}

local NOTICE: { [string]: string } = HostActions.NOTICE :: any
local REASON_TEXT: { [string]: string } = HostActions.REASON_TEXT :: any

local chatMuted: { [number]: boolean } = {}
local removed: { [number]: boolean } = {}
local mods: { [number]: boolean } = {}

local function applyChat(source: TextSource)
	source.CanSend = not chatMuted[source.UserId]
end

local function applyChatToAll(userId: number)
	for _, item in TextChatService:GetDescendants() do
		if item:IsA("TextSource") and item.UserId == userId then
			applyChat(item)
		end
	end
end

local function sendAway(player: Player)
	local ok = Teleporter.toLounge(player)
	if not ok then
		-- Teleports don't work in Studio (or failed live): the player still has to go.
		player:Kick("The host removed you from this room.")
	end
end

type Result = { ok: boolean, message: string? }

local function act(
	player: Player,
	request: { action: HostActions.Action, userId: number, seat: number? }
): Result
	local target = Players:GetPlayerByUserId(request.userId)
	local allowed, reason =
		HostActions.check(player.UserId, RoomStateService.hostUserId(), request.userId, target ~= nil)
	if not allowed or not target then
		return { ok = false, message = REASON_TEXT[reason or "NotHere"] }
	end

	local action = request.action
	if action == "chatMute" or action == "chatUnmute" then
		local muted = action == "chatMute"
		if muted then
			chatMuted[target.UserId] = true
		else
			chatMuted[target.UserId] = nil
		end
		target:SetAttribute("HR_ChatMuted", muted)
		applyChatToAll(target.UserId)
	elseif action == "voiceMute" or action == "voiceUnmute" then
		VoiceService.setMutedByHost(target, action == "voiceMute")
	elseif action == "toAudience" or action == "moveSeat" then
		if action == "moveSeat" and not request.seat then
			return { ok = false, message = "Pick a seat first." }
		end
		local moved: boolean, message: string?
		if action == "moveSeat" then
			moved, message = SeatService.hostMove(target, "table", request.seat)
		else
			moved, message = SeatService.hostMove(target, "audience", nil)
		end
		if not moved then
			return { ok = false, message = message }
		end
	elseif action == "modAdd" or action == "modRemove" then
		local isMod = action == "modAdd"
		if isMod then
			mods[target.UserId] = true
		else
			mods[target.UserId] = nil
		end
		target:SetAttribute("HR_Mod", isMod)
	elseif action == "remove" then
		removed[target.UserId] = true
		NetServer.fire("Moderation_Notice", target, NOTICE.remove)
		Log.info("Moderation", `{player.Name} removed {target.Name}`)
		task.delay(1.5, sendAway, target)
		return { ok = true }
	end

	Log.info("Moderation", `{player.Name}: {action} {target.Name}`)
	NetServer.fire("Moderation_Notice", target, NOTICE[action])
	return { ok = true }
end

function ModerationService.init()
	NetServer.handle("Host_Action", act)
end

function ModerationService.start()
	TextChatService.DescendantAdded:Connect(function(item)
		if item:IsA("TextSource") then
			applyChat(item)
		end
	end)
	Players.PlayerAdded:Connect(function(player: Player)
		if mods[player.UserId] then
			player:SetAttribute("HR_Mod", true) -- they left and came back
		end
		if removed[player.UserId] then
			NetServer.fire("Moderation_Notice", player, "The host removed you from this room.")
			task.delay(2, sendAway, player)
		end
	end)
	if RunService:IsStudio() then
		Log.info("Moderation", "Studio: Remove kicks instead of teleporting")
	end
end

return ModerationService
