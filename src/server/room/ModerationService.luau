--!strict
-- Host and mod tools in a room: mute/unmute chat and voice, seat, unseat, change seat, and
-- for the host also mods, kick and ban. Every request is checked on the server
-- (HostActions.check). Also passes the room on when the host leaves (HostActions.nextHost).
--
--   Chat mute  : TextChatService's own permission, TextSource.CanSend = false.
--   Voice mute : VoiceService (nobody in the room can hear the player).
--   Mod        : Player attribute HR_Mod, for this server only.
--   Kick       : back to the Lounge; they can come back.
--   Ban        : back to the Lounge, and kept out of this room until it closes.
--
-- Mute state is shown to everyone through Player attributes HR_ChatMuted and
-- HR_VoiceMuted; the target also gets a notice (Moderation_Notice).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local HostActions = require(ReplicatedStorage.Shared.Room.HostActions)
local RaisedHands = require(ReplicatedStorage.Shared.Room.RaisedHands)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Teleporter = require(script.Parent.Parent.Common.Teleporter)
local VoiceService = require(script.Parent.Parent.Common.VoiceService)
local RoomStateService = require(script.Parent.RoomStateService)
local SeatService = require(script.Parent.SeatService)
local GameService = require(script.Parent.GameService)

local ModerationService = {}

local REASON_TEXT: { [string]: string } = HostActions.REASON_TEXT :: any

local chatMuted: { [number]: boolean } = {}
local banned: { [number]: boolean } = {}
-- Both count up, so a lower number came first.
local modOrder: { [number]: number } = {} -- userId -> when they were made a mod
local joinOrder: { [number]: number } = {}
local counter = 0

local HOST_GRACE = 20 -- seconds a new room waits for its creator to arrive

local function nextNumber(): number
	counter += 1
	return counter
end

local function notify(player: Player, action: string)
	local notice = HostActions.NOTICE[action]
	if notice then
		NetServer.fire("Moderation_Notice", player, notice.text, notice.kind)
	end
end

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
		player:Kick("You were removed from this room.")
	end
end

type Result = { ok: boolean, message: string? }

local function act(
	player: Player,
	request: { action: HostActions.Action, userId: number, seat: number? }
): Result
	local target = Players:GetPlayerByUserId(request.userId)
	local allowed, reason = HostActions.check(
		request.action,
		player.UserId,
		player:GetAttribute("HR_Mod") == true,
		RoomStateService.hostUserId(),
		request.userId,
		target ~= nil
	)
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
		local moved: boolean, message: string?
		if action == "moveSeat" then
			moved, message = SeatService.hostMove(target, "table", request.seat)
		else
			if target:GetAttribute("HR_InMatch") == true then
				-- A bot plays on for them, as when they leave the game themselves.
				local left = GameService.leave(target)
				if not left.ok then
					return left
				end
			end
			moved, message = SeatService.hostMove(target, "audience", nil)
		end
		if not moved then
			return { ok = false, message = message }
		end
	elseif action == "modAdd" or action == "modRemove" then
		local isMod = action == "modAdd"
		if isMod then
			modOrder[target.UserId] = modOrder[target.UserId] or nextNumber()
			target:SetAttribute(RaisedHands.ATTRIBUTE, nil) -- they can seat themselves now
		else
			modOrder[target.UserId] = nil
		end
		target:SetAttribute("HR_Mod", isMod)
	elseif action == "kick" or action == "ban" then
		if action == "ban" then
			banned[target.UserId] = true
		end
		modOrder[target.UserId] = nil -- not a mod any more if they come back
		target:SetAttribute("HR_Mod", false)
		joinOrder[target.UserId] = nil -- on their way out: never the next host
		task.delay(1.5, sendAway, target)
	end

	Log.info("Moderation", `{player.Name}: {action} {target.Name}`)
	notify(target, action)
	local line = HostActions.chatLine(action, player.DisplayName, target.DisplayName)
	if line then
		local undone = action == "chatUnmute" or action == "voiceUnmute"
		NetServer.fireAll("Moderation_Announce", line, not undone)
	end
	return { ok = true }
end

-- If the host isn't here, the first mod takes over, or else whoever's been here longest.
local function ensureHost()
	if joinOrder[RoomStateService.hostUserId()] then
		return
	end
	local people: { HostActions.Candidate } = {}
	for _, player in Players:GetPlayers() do
		local joined = joinOrder[player.UserId] -- nil once they're on their way out
		if joined and not banned[player.UserId] then
			table.insert(people, {
				userId = player.UserId,
				joined = joined,
				mod = modOrder[player.UserId],
				muted = chatMuted[player.UserId] == true or player:GetAttribute("HR_VoiceMuted") == true,
			})
		end
	end
	local id = HostActions.nextHost(people)
	local player = if id then Players:GetPlayerByUserId(id) else nil
	if not player then
		return
	end
	RoomStateService.setHost(player.UserId)
	player:SetAttribute(RaisedHands.ATTRIBUTE, nil)
	NetServer.fire("Moderation_Notice", player, "You're now the host of this room.", "host")
	Log.info("Moderation", `the host is away: {player.Name} takes over`)
end

local function onPlayerAdded(player: Player)
	joinOrder[player.UserId] = nextNumber()
	if modOrder[player.UserId] then
		player:SetAttribute("HR_Mod", true) -- they left and came back
	end
	if banned[player.UserId] then
		notify(player, "ban")
		task.delay(2, sendAway, player)
	end
	-- Someone with the code can get here before the room's creator does.
	task.delay(HOST_GRACE, ensureHost)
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
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		joinOrder[player.UserId] = nil
		if RoomStateService.isHost(player) then
			ensureHost()
		end
	end)
	if RunService:IsStudio() then
		Log.info("Moderation", "Studio: Kick and Ban disconnect instead of teleporting")
	end
end

return ModerationService
