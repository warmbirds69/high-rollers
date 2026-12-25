--!strict
-- Client side of Roblox voice chat (audio API).
--
--  * Eligibility: Roblox's own check (IsVoiceEnabledForUserIdAsync); never bypassed.
--  * Room mix: when the project's EnableDefaultVoice is off, every other player's
--    voice input ("HR_Voice", made by the server's VoiceService) is wired through
--    a per-player AudioFader into one AudioDeviceOutput, so everyone sounds the same
--    wherever they sit. The per-player fader is what "Mute for me" turns down.
--    If default voice is on, Roblox plays voices itself and only detection runs.
--  * Speaking detection: an AudioAnalyzer on each input, read here on the client.
--    Levels aren't replicated, so each client measures for itself; the indicator is
--    for display only and never decides anything on the server.
--
-- Everything is wrapped so a missing or changed audio API only turns indicators off.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local VoiceChatService = game:GetService("VoiceChatService")

local Value = require(script.Parent.Parent.UI.Core.Value)
local Signal = require(game:GetService("ReplicatedStorage").Shared.Util.Signal)
local NetClient = require(game:GetService("ReplicatedStorage").Shared.Net.Client)

export type Status = "checking" | "available" | "unavailable" | "error"

local VoiceController = {}

VoiceController.Status = (Value.new("checking") :: any) :: Value.Value<Status>
-- (userId, speaking)
VoiceController.SpeakingChanged = Signal.new() :: Signal.Signal<number, boolean>
-- (userId, level 0..1) how loud someone is right now, for the voice border
VoiceController.LevelChanged = Signal.new() :: Signal.Signal<number, number>
-- (userId) mic mute, host mute or "mute for me" changed
VoiceController.MuteChanged = Signal.new() :: Signal.Signal<number>

local SPEAK_LEVEL = 0.02 -- RmsLevel above this counts as talking
local SILENCE_HOLD = 0.45 -- seconds below the level before the ring turns off
local POLL = 1 / 30
local QUIET = 0.008 -- RmsLevel treated as silence (room noise)
local LOUD = 0.12 -- RmsLevel that fills the border completely

type Entry = {
	player: Player,
	input: AudioDeviceInput,
	analyzer: AudioAnalyzer,
	fader: AudioFader?,
	instances: { Instance },
	speaking: boolean,
	lastLoud: number,
	level: number,
}

local entries: { [number]: Entry } = {}
-- Per-player listening volume on this client (0..1, default 1). 0 = muted for me.
local volumes: { [number]: number } = {}
local function volumeOf(userId: number): number
	return volumes[userId] or 1
end
local mixFolder: Folder? = nil
local output: AudioDeviceOutput? = nil
local mixing = false
local watchCharacter: (player: Player) -> ()
local applyEmitters: (player: Player) -> ()

local function defaultVoiceOn(): boolean
	local ok, value = pcall(function()
		return (VoiceChatService :: any).EnableDefaultVoice
	end)
	return not ok or value ~= false
end

-- Roblox's mic button may switch the input off (Active) rather than set Muted,
-- so either one counts as muted.
local function inputMuted(input: AudioDeviceInput): boolean
	local ok, muted = pcall(function()
		return input.Muted == true or input.Active == false
	end)
	return ok and muted
end

local function wire(source: Instance, target: Instance, parent: Instance): Wire
	local w = Instance.new("Wire")
	w.SourceInstance = source
	w.TargetInstance = target
	w.Parent = parent
	return w
end

local function folder(): Folder
	if mixFolder then
		return mixFolder
	end
	local f = Instance.new("Folder")
	f.Name = "HR_VoiceMix"
	-- Client-only instances: other players never see this mix.
	f.Parent = game:GetService("SoundService")
	mixFolder = f
	return f
end

local function getOutput(): AudioDeviceOutput
	if output then
		return output
	end
	local out = Instance.new("AudioDeviceOutput")
	out.Name = "RoomOutput"
	out.Parent = folder()
	output = out
	return out
end

local function setSpeaking(entry: Entry, speaking: boolean)
	if entry.speaking ~= speaking then
		entry.speaking = speaking
		VoiceController.SpeakingChanged:Fire(entry.player.UserId, speaking)
	end
end

local function untrack(userId: number)
	local entry = entries[userId]
	if not entry then
		return
	end
	entries[userId] = nil
	setSpeaking(entry, false)
	VoiceController.LevelChanged:Fire(userId, 0)
	for _, item in entry.instances do
		item:Destroy()
	end
end

local function track(player: Player, input: AudioDeviceInput)
	untrack(player.UserId)
	local ok, err = pcall(function()
		local parent = folder()
		local analyzer = Instance.new("AudioAnalyzer")
		analyzer.Name = `Analyzer_{player.UserId}`
		analyzer.Parent = parent
		local instances: { Instance } = { analyzer, wire(input, analyzer, parent) }

		local fader: AudioFader? = nil
		-- Never play your own voice back to yourself.
		if mixing and player ~= Players.LocalPlayer then
			local f = Instance.new("AudioFader")
			f.Name = `Fader_{player.UserId}`
			f.Volume = volumeOf(player.UserId)
			f.Parent = parent
			table.insert(instances, f)
			table.insert(instances, wire(input, f, parent))
			table.insert(instances, wire(f, getOutput(), parent))
			fader = f
		end

		local entry: Entry = {
			player = player,
			input = input,
			analyzer = analyzer,
			fader = fader,
			instances = instances,
			speaking = false,
			lastLoud = 0,
			level = 0,
		}
		entries[player.UserId] = entry
		print(`[HR:Voice] listening to {player.Name} ({if fader then "room mix" else "level only"})`)
		local function onMuted()
			VoiceController.MuteChanged:Fire(player.UserId)
			if player == Players.LocalPlayer then
				-- Only this client knows its own mic state: tell the server so others see it.
				local muted = inputMuted(input)
				print(
					`[HR:Voice] your mic is {if muted then "muted" else "on"} (Muted={input.Muted}, Active={input.Active})`
				)
				NetClient.fire("Voice_MicState", muted)
			end
		end
		input:GetPropertyChangedSignal("Muted"):Connect(onMuted)
		input:GetPropertyChangedSignal("Active"):Connect(onMuted)
		if player == Players.LocalPlayer then
			NetClient.fire("Voice_MicState", inputMuted(input))
		end
		VoiceController.MuteChanged:Fire(player.UserId)
	end)
	if not ok then
		warn(`[HR:Voice] couldn't set up voice for {player.Name}: {err}`)
	end
end

local function watchPlayer(player: Player)
	local function check(child: Instance)
		if child:IsA("AudioDeviceInput") then
			track(player, child)
		end
	end
	player.ChildAdded:Connect(check)
	for _, child in player:GetChildren() do
		check(child)
	end
	if not mixing then
		watchCharacter(player)
	end
	for _, name in { "HR_VoiceMuted", "HR_MicMuted", "HR_AudienceMic" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if not mixing then
				applyEmitters(player)
			end
			VoiceController.MuteChanged:Fire(player.UserId)
		end)
	end
end

---------------------------------------------------------------- default voice: flat volume + mute for me
-- With Roblox's default voice, each character carries an AudioEmitter. A flat
-- distance curve makes everyone in the room equally loud wherever the camera is;
-- a zero curve is "Mute for me". Both are set on this client only.
local SILENT = { [0] = 0, [2000] = 0 }

applyEmitters = function(player: Player)
	local character = player.Character
	if not character or player == Players.LocalPlayer then
		return
	end
	for _, item in character:GetDescendants() do
		if item:IsA("AudioEmitter") then
			pcall(function()
				-- Audience mics are off in rooms (the server blocks them too).
				local v = if player:GetAttribute("HR_AudienceMic") == false
					then 0
					else volumeOf(player.UserId)
				item:SetDistanceAttenuation(if v <= 0 then SILENT else { [0] = v, [2000] = v })
			end)
		end
	end
end

local function hasEmitter(player: Player): boolean
	local character = player.Character
	return character ~= nil and character:FindFirstChildWhichIsA("AudioEmitter", true) ~= nil
end

watchCharacter = function(player: Player)
	local function onCharacter(character: Model)
		character.DescendantAdded:Connect(function(item)
			if item:IsA("AudioEmitter") then
				task.defer(applyEmitters, player)
				VoiceController.MuteChanged:Fire(player.UserId)
			end
		end)
		applyEmitters(player)
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		onCharacter(player.Character)
	end
end

---------------------------------------------------------------- queries

function VoiceController.hasVoice(userId: number): boolean
	return entries[userId] ~= nil
end

function VoiceController.level(userId: number): number
	local entry = entries[userId]
	return if entry then entry.level else 0
end

function VoiceController.isSpeaking(userId: number): boolean
	local entry = entries[userId]
	return entry ~= nil and entry.speaking
end

-- Muted by their own mic button, by the host, or because they sit in the audience.
function VoiceController.isMuted(userId: number): boolean
	local player = Players:GetPlayerByUserId(userId)
	if
		player
		and (
			player:GetAttribute("HR_VoiceMuted") == true
			or player:GetAttribute("HR_MicMuted") == true
			or player:GetAttribute("HR_AudienceMic") == false
		)
	then
		return true
	end
	local entry = entries[userId]
	if not entry then
		return false
	end
	return inputMuted(entry.input)
end

-- Muted by the host or a mod: shown in red.
function VoiceController.isMutedByStaff(userId: number): boolean
	local player = Players:GetPlayerByUserId(userId)
	return player ~= nil and player:GetAttribute("HR_VoiceMuted") == true
end

-- "Mute for me": through the room mix, or the character's voice emitter.
function VoiceController.canMuteLocally(userId: number): boolean
	local entry = entries[userId]
	if entry and entry.fader then
		return true
	end
	local player = Players:GetPlayerByUserId(userId)
	return player ~= nil and player ~= Players.LocalPlayer and hasEmitter(player)
end

function VoiceController.isLocallyMuted(userId: number): boolean
	return volumeOf(userId) <= 0
end

function VoiceController.volume(userId: number): number
	return volumeOf(userId)
end

-- How loud this player sounds to you (0..1). Only changes your own game.
function VoiceController.setVolume(userId: number, volume: number)
	local v = math.clamp(volume, 0, 1)
	local wasMuted = volumeOf(userId) <= 0
	if v == 1 then
		volumes[userId] = nil
	else
		volumes[userId] = v
	end
	local entry = entries[userId]
	if entry and entry.fader then
		entry.fader.Volume = v
	end
	local player = Players:GetPlayerByUserId(userId)
	if player then
		applyEmitters(player)
	end
	if wasMuted ~= (v <= 0) then
		VoiceController.MuteChanged:Fire(userId)
	end
end

function VoiceController.setLocallyMuted(userId: number, muted: boolean)
	VoiceController.setVolume(userId, if muted then 0 else 1)
end

---------------------------------------------------------------- start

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

	mixing = not defaultVoiceOn()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		task.spawn(watchPlayer, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		untrack(player.UserId)
	end)

	-- Tells the tester why there is no voice border, instead of failing silently.
	task.delay(10, function()
		if not entries[Players.LocalPlayer.UserId] then
			warn(
				"[HR:Voice] no voice input for you yet. Check: voice enabled on your account, "
					.. "VoiceChatService.UseAudioApi = Enabled, and the mic isn't muted."
			)
		end
	end)

	-- In rooms, tell the server how loud MY mic is while I talk (shared camera).
	local inRoom = game:GetService("ReplicatedStorage"):FindFirstChild("HR_Room") ~= nil
	local lastSent, lastSentAt = 0, 0
	local function report(level: number, now: number)
		if not inRoom then
			return
		end
		local rounded = math.floor(level * 10 + 0.5) / 10
		if rounded <= 0 and lastSent <= 0 then
			return
		end
		-- While talking: refresh every 0.4 s; stopping is sent at once.
		if rounded > 0 and now - lastSentAt < 0.4 then
			return
		end
		lastSent, lastSentAt = rounded, now
		NetClient.fire("Voice_Speaking", rounded)
	end

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < POLL then
			return
		end
		elapsed = 0
		local now = os.clock()
		for _, entry in entries do
			local userId = entry.player.UserId
			local ok, rms = pcall(function()
				return entry.analyzer.RmsLevel
			end)
			local muted = VoiceController.isMuted(userId)
			local raw = if ok
					and type(rms) == "number"
					and not muted
				then math.clamp((rms - QUIET) / (LOUD - QUIET), 0, 1)
				else 0
			-- Rise fast, fall slowly, so the border breathes with the voice.
			local target = math.sqrt(raw)
			local level = if target > entry.level
				then entry.level + (target - entry.level) * 0.6
				else entry.level + (target - entry.level) * 0.18
			if level < 0.02 then
				level = 0
			end
			if math.abs(level - entry.level) > 0.01 or (level == 0 and entry.level ~= 0) then
				entry.level = level
				VoiceController.LevelChanged:Fire(userId, level)
			end
			if ok and type(rms) == "number" and rms > SPEAK_LEVEL and not muted then
				entry.lastLoud = now
				setSpeaking(entry, true)
			elseif now - entry.lastLoud > SILENCE_HOLD then
				setSpeaking(entry, false)
			end
			if entry.player == Players.LocalPlayer then
				report(if entry.speaking then math.max(level, 0.1) else 0, now)
			end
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
