--!strict
-- Roblox voice chat on the audio API (VoiceChatService.UseAudioApi = Enabled).
--
-- HIGH ROLLERS rooms are a "table talk": everyone in the room hears everyone at the
-- same volume, like a call, instead of voices fading with distance from the camera.
-- For that the project turns EnableDefaultVoice off and this service gives each
-- player one AudioDeviceInput ("HR_Voice") under their Player; each client then
-- mixes those inputs itself (client VoiceController). Roblox still decides who may
-- use voice: the input only carries audio for eligible, opted-in players.
--
-- If default voice is left on (for example the setting didn't sync), Roblox creates
-- the inputs itself; this service then just uses those, so voice never breaks.
--
-- Host voice mute, and audience mics in rooms (only the table talks): the input's
-- access list is set so nobody can hear it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local VoiceChatService = game:GetService("VoiceChatService")

local Log = require(ReplicatedStorage.Shared.Util.Log)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)

local VoiceService = {}

local INPUT_NAME = "HR_Voice"
local mutedByHost: { [number]: boolean } = {}
local audienceOnly: { [number]: boolean } = {}

local function defaultVoiceOn(): boolean
	local ok, value = pcall(function()
		return (VoiceChatService :: any).EnableDefaultVoice
	end)
	return not ok or value ~= false
end

local function inputOf(player: Player): AudioDeviceInput?
	local input = player:FindFirstChildWhichIsA("AudioDeviceInput")
	return input
end

local function applyAccess(player: Player)
	local input = inputOf(player)
	if not input then
		return
	end
	local ok, err = pcall(function()
		if mutedByHost[player.UserId] or audienceOnly[player.UserId] then
			-- "Allow" with an empty list: nobody can hear this input.
			input.AccessType = Enum.AccessModifierType.Allow
		else
			input.AccessType = Enum.AccessModifierType.Deny
		end
		input:SetUserIdAccessList({})
	end)
	if not ok then
		Log.warn("Voice", `couldn't set access for {player.Name}: {err}`)
	end
end

local function onPlayerAdded(player: Player)
	if not defaultVoiceOn() and not inputOf(player) then
		local ok, err = pcall(function()
			local input = Instance.new("AudioDeviceInput")
			input.Name = INPUT_NAME
			input.Player = player
			input.Parent = player
		end)
		if not ok then
			Log.warn("Voice", `couldn't create voice input for {player.Name}: {err}`)
		end
	end
	player.ChildAdded:Connect(function(child)
		if child:IsA("AudioDeviceInput") then
			applyAccess(player)
		end
	end)
	applyAccess(player)
end

-- Host mute for this room (everyone stops hearing the player).
function VoiceService.setMutedByHost(player: Player, muted: boolean)
	if muted then
		mutedByHost[player.UserId] = true
	else
		mutedByHost[player.UserId] = nil
	end
	player:SetAttribute("HR_VoiceMuted", muted)
	applyAccess(player)
end

-- Rooms: players in the audience can't be heard; they talk in chat instead.
-- HR_AudienceMic = false tells every client this player's mic is off for now.
function VoiceService.setAudienceOnly(player: Player, inAudience: boolean)
	if inAudience then
		audienceOnly[player.UserId] = true
	else
		audienceOnly[player.UserId] = nil
	end
	player:SetAttribute("HR_AudienceMic", if inAudience then false else nil)
	applyAccess(player)
end

function VoiceService.init()
	-- Display only: a player's own mic mute, shown as a badge on their picture.
	NetServer.on("Voice_MicState", function(player: Player, muted: boolean)
		player:SetAttribute("HR_MicMuted", muted)
	end)
end

function VoiceService.start()
	Log.info(
		"Voice",
		if defaultVoiceOn() then "default voice is on (spatial)" else "room voice mix (non-spatial)"
	)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		audienceOnly[player.UserId] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

return VoiceService
