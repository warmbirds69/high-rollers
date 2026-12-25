--!strict
-- Keeps the room gently alive on this client: breathing glows, firelight, candles, a slow
-- chandelier, blinking city beacons, and quiet lounge sound. Map parts opt in with an
-- HR_Ambient attribute (tools/maps/gold-room). "Reduce motion" and "Potato mode" hold
-- the movement still, and Settings > "Room music" turns the sound off.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Sound = require(ReplicatedStorage.Shared.Config.Sound)

local RoomAmbience = {}

local STEP = 1 / 30 -- seconds between updates

-- Now and then: chips being handled, glasses touching.
local MOMENTS = {
	"rbxassetid://9114551970",
	"rbxassetid://9114551884",
	"rbxassetid://9114596112",
	"rbxassetid://9114596664",
	"rbxassetid://9114596148",
}
local MOMENT_VOLUME = 0.1 * Sound.level("ambience")
local MOMENT_GAP = NumberRange.new(7, 18)

type Glow = { color: Color3, phase: number }

local function dim(color: Color3, scale: number): Color3
	return Color3.new(color.R * scale, color.G * scale, color.B * scale)
end

local function movement(map: Instance)
	local groups: { [string]: { [BasePart]: Glow } } = {}
	local fires: { [Light]: number } = {}
	local keys: { [Light]: number } = {}
	local rings: { [BasePart]: CFrame } = {}

	local function add(item: Instance)
		local kind = item:GetAttribute("HR_Ambient")
		if type(kind) ~= "string" or not item:IsA("BasePart") then
			return
		end
		local source = item:FindFirstChildWhichIsA("Light")
		if kind == "Turn" then
			rings[item] = item.CFrame
		elseif source then
			local set = if kind == "Fire" then fires else keys
			set[source] = source.Brightness
		else
			groups[kind] = groups[kind] or {}
			groups[kind][item] = {
				color = item.Color,
				phase = item.Position.X * 0.7 + item.Position.Z * 0.4,
			}
		end
	end
	for _, item in map:GetDescendants() do
		add(item)
	end
	-- When the map changes, its parts leave and others come.
	map.DescendantAdded:Connect(function(item)
		if item:GetAttribute("HR_Ambient") then
			task.wait(0.5) -- its light may arrive after it
			if item:IsDescendantOf(map) then
				add(item)
			end
		end
	end)
	map.DescendantRemoving:Connect(function(item)
		if item:IsA("Light") then
			fires[item], keys[item] = nil, nil
		elseif item:IsA("BasePart") then
			rings[item] = nil
			for _, list in groups do
				list[item] = nil
			end
		end
	end)

	local function each(kind: string, scale: (Glow) -> number)
		local list: { [BasePart]: Glow } = groups[kind] or {}
		for item, glow in list do
			item.Color = dim(glow.color, scale(glow))
		end
	end

	local me = Players.LocalPlayer
	local waited = 0
	local wasStill = false
	RunService.Heartbeat:Connect(function(dt)
		waited += dt
		if waited < STEP then
			return
		end
		waited = 0
		local still = me:GetAttribute("HR_ReducedMotion") == true or me:GetAttribute("HR_PotatoMode") == true
		if still and wasStill then
			return
		end
		wasStill = still
		local t = if still then 0 else os.clock()
		local flicker = if still then 0 else math.noise(t * 2.6, 3.7) * 0.5 + math.noise(t * 7, 9.1) * 0.25
		for source, base in fires do
			source.Brightness = base * (1 + flicker)
		end
		for source, base in keys do
			source.Brightness = base * (1 + math.sin(t * 0.35) * 0.05)
		end
		each("Fire", function()
			return 0.85 + flicker * 0.5
		end)
		each("Candle", function(glow)
			return if still then 0.9 else 0.85 + math.noise(t * 4, glow.phase) * 0.3
		end)
		each("Breathe", function(glow)
			return 0.86 + math.sin(t * 0.6 + glow.phase * 0.05) * 0.14
		end)
		each("Blink", function(glow)
			return if still or (t + glow.phase) % 2.4 < 0.5 then 1 else 0.12
		end)
		-- The rings are round, so what shows is their tilt wandering round once in a few minutes.
		local turn = CFrame.Angles(0, t * 0.05, 0)
		for ring, home in rings do
			local lean = home.Rotation
			ring.CFrame = CFrame.new(home.Position) * turn * lean * turn:Inverse()
		end
	end)
end

local function wire(from: Instance, to: Instance)
	local w = Instance.new("Wire")
	w.SourceInstance = from
	w.TargetInstance = to
	w.Parent = to
end

-- The music and the room tone follow the room, also when its map changes.
local function sound()
	local folder = Instance.new("Folder")
	folder.Name = "RoomAmbience"
	local output = Instance.new("AudioDeviceOutput")
	output.Parent = folder
	local master = Instance.new("AudioFader")
	master.Name = "Master"
	master.Parent = folder
	wire(master, output)

	local function player(name: string, volume: number): AudioPlayer
		local p = Instance.new("AudioPlayer")
		p.Name = name
		p.Volume = volume
		p.Parent = folder
		wire(p, master)
		return p
	end

	local tone = player("RoomTone", 0)
	tone.Looping = true
	local music = player("Music", 0)
	local moment = player("Moment", MOMENT_VOLUME)
	folder.Parent = SoundService

	local me = Players.LocalPlayer
	local function on(): boolean
		return me:GetAttribute("HR_RoomSound") ~= false
	end

	local place = ReplicatedStorage:FindFirstChild("HR_Room")
	local room = Sound.ROOMS.GoldRoom
	local track = 1
	local function playTrack()
		music.Asset = `rbxassetid://{room.music[track]}`
		music.TimePosition = 0
		music:Play()
	end
	music.Ended:Connect(function()
		track = track % #room.music + 1
		playTrack()
	end)
	local function settle()
		local id = place and place:GetAttribute("EnvironmentId")
		room = if type(id) == "string" and Sound.ROOMS[id] then Sound.ROOMS[id] else Sound.ROOMS.GoldRoom
		tone.Volume = room.toneVolume * Sound.level("ambience")
		tone.Asset = `rbxassetid://{room.tone}`
		tone:Play()
		music.Volume = room.musicVolume * Sound.level("music")
		track = math.random(#room.music)
		playTrack()
	end
	if place then
		place:GetAttributeChangedSignal("EnvironmentId"):Connect(settle)
	end

	local function apply()
		master.Volume = if on() then 1 else 0
	end
	me:GetAttributeChangedSignal("HR_RoomSound"):Connect(apply)
	apply()
	settle()

	task.spawn(function()
		while true do
			task.wait(math.random() * (MOMENT_GAP.Max - MOMENT_GAP.Min) + MOMENT_GAP.Min)
			if on() then
				moment.Asset = MOMENTS[math.random(#MOMENTS)]
				moment.PlaybackSpeed = 0.95 + math.random() * 0.1
				moment.TimePosition = 0
				moment:Play()
			end
		end
	end)
end

function RoomAmbience.start(map: Instance)
	movement(map)
	sound()
end

return RoomAmbience
