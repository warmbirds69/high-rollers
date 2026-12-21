--!strict
-- Shared room camera: decides who everyone's camera shows (CameraRules) and publishes
-- it as the HR_Room attribute CameraFocus (UserId, 0 = room view).
--
-- Input:
--   * Voice_Speaking from each client about ITS OWN mic (level 0..1). Only the
--     speaker's client can measure their voice reliably; the server ignores reports
--     from players who are muted (mic or host) or have no voice input.
--   * Chat messages only count as activity (chip rewards); they never move the camera.
--     Seen through the general channel's delivery callback, which always returns true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")

local CameraRules = require(ReplicatedStorage.Shared.Room.CameraRules)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)

local CameraDirector = {}

local TICK = 0.1

type Report = { level: number, at: number }

local reports: { [number]: Report } = {}
-- os.clock() of each player's last talk or chat message (for chip activity rewards).
local lastActive: { [number]: number } = {}
local state = CameraRules.new()
local folder: Instance

local function canBeHeard(player: Player): boolean
	return player:GetAttribute("HR_MicMuted") ~= true
		and player:GetAttribute("HR_VoiceMuted") ~= true
		and player:GetAttribute("HR_AudienceMic") ~= false
		and player:FindFirstChildWhichIsA("AudioDeviceInput") ~= nil
end

local function speakingNow(now: number): { [number]: number }
	local speakers: { [number]: number } = {}
	for userId, report in reports do
		local player = Players:GetPlayerByUserId(userId)
		if not player or now - report.at > CameraRules.SPEAK_TIMEOUT or not canBeHeard(player) then
			reports[userId] = nil
		elseif report.level > 0 then
			speakers[userId] = report.level
		end
	end
	return speakers
end

local function publish()
	local focus = state.focus or 0
	if folder:GetAttribute("CameraFocus") ~= focus then
		folder:SetAttribute("CameraFocus", focus)
	end
end

local function watchChat()
	local channels = TextChatService:WaitForChild("TextChannels", 30)
	local general = channels and channels:WaitForChild("RBXGeneral", 30)
	if not (general and general:IsA("TextChannel")) then
		Log.warn("Camera", "no general chat channel; chat activity is not tracked")
		return
	end
	local seen: { [string]: boolean } = {}
	general.ShouldDeliverCallback = function(message: TextChatMessage, _recipient: TextSource): boolean
		-- Called once per recipient: react once per message.
		local id = message.MessageId
		local source = message.TextSource
		if source and id ~= "" and not seen[id] then
			seen[id] = true
			task.delay(10, function()
				seen[id] = nil
			end)
			-- Chat counts as activity (chip rewards) but never moves the camera:
			-- only voice does (ayds 2026-12-21).
			lastActive[source.UserId] = os.clock()
		end
		return true
	end
end

-- Seconds since the player last talked or chatted (math.huge = never).
function CameraDirector.secondsSinceActive(userId: number): number
	local at = lastActive[userId]
	return if at then os.clock() - at else math.huge
end

function CameraDirector.init()
	folder = ReplicatedStorage:WaitForChild("HR_Room")
	folder:SetAttribute("CameraFocus", 0)
	NetServer.on("Voice_Speaking", function(player: Player, level: number)
		if level <= 0 then
			reports[player.UserId] = nil
		elseif canBeHeard(player) then
			reports[player.UserId] = { level = level, at = os.clock() }
			lastActive[player.UserId] = os.clock()
		end
	end)
end

function CameraDirector.start()
	Players.PlayerRemoving:Connect(function(player)
		reports[player.UserId] = nil
		lastActive[player.UserId] = nil
		state = CameraRules.drop(state, player.UserId)
		publish()
	end)
	task.spawn(watchChat)
	while true do
		local now = os.clock()
		state = CameraRules.step(state, speakingNow(now), now)
		publish()
		task.wait(TICK)
	end
end

return CameraDirector
