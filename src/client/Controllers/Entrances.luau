--!nonstrict
-- Chip-shop entrances, played by every client when the server sends Shop_Effect
-- (userId, entranceId) as a player takes a table seat:
--   * Spotlight Entrance: a spotlight snaps on above the seat, a gold burst and a chime.
--   * Red Carpet Entrance: a red carpet with gold edges rolls out from the seat, then a
--     camera flash goes off.
-- Room only (it needs the seats from RoomContext).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local Sound = require(ReplicatedStorage.Shared.Config.Sound)

local Entrances = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local CHIME = "rbxasset://sounds/electronicpingshort.wav"
local GOLD = Color3.fromRGB(212, 175, 55)
local GOLD_SOFT = Color3.fromRGB(241, 210, 122)
local CARPET = Color3.fromRGB(150, 22, 36)

local context = nil
local root: Folder

local function anchored(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = root
	return p
end

local function seatOf(player: Player): BasePart?
	local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	if not (spot and context) then
		return nil
	end
	local list = if spot.kind == "table" then context.tableSeats else context.audienceSpots
	return list[spot.index]
end

local function chime(at: BasePart, speed: number)
	local sound = Instance.new("Sound")
	sound.SoundId = CHIME
	sound.Volume = 0.7 * Sound.level("ui")
	sound.PlaybackSpeed = speed
	sound.RollOffMaxDistance = 150
	sound.Parent = at
	sound:Play()
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
end

local function burst(at: BasePart, color: Color3, count: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARKLE
	e.Rate = 0
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Speed = NumberRange.new(5, 9)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Drag = 3
	e.Acceleration = Vector3.new(0, -3, 0)
	e.Size = NumberSequence.new(0.4, 0)
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Parent = at
	e:Emit(count)
	task.delay(2, function()
		e:Destroy()
	end)
end

-- The floor under a point (the map, not players).
local function floorBelow(position: Vector3): number
	local params = RaycastParams.new()
	local ignore = { root }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.FilterType = Enum.RaycastFilterType.Exclude
	local hit = workspace:Raycast(position, Vector3.new(0, -30, 0), params)
	return if hit then hit.Position.Y else position.Y - 2
end

local function spotlight(player: Player, seat: BasePart)
	local lamp = anchored(
		Vector3.one * 0.5,
		seat.CFrame * CFrame.new(0, 16, 0),
		GOLD_SOFT,
		Enum.Material.SmoothPlastic
	)
	lamp.Transparency = 1
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 28
	light.Range = 24
	light.Brightness = 0
	light.Color = Color3.fromRGB(255, 232, 180)
	light.Shadows = true
	light.Parent = lamp
	-- A soft visible beam: a tall faint cylinder.
	local beam = anchored(
		Vector3.new(15, 3.4, 3.4),
		seat.CFrame * CFrame.new(0, 8, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(255, 236, 190),
		Enum.Material.Neon
	)
	beam.Shape = Enum.PartType.Cylinder
	beam.Transparency = 1

	TweenService:Create(light, TweenInfo.new(0.15), { Brightness = 7 }):Play()
	TweenService:Create(beam, TweenInfo.new(0.15), { Transparency = 0.88 }):Play()
	local head = player.Character and player.Character:FindFirstChild("Head")
	local at = if head and head:IsA("BasePart") then head else seat
	chime(at, 1)
	burst(at, GOLD, 50)
	task.delay(2.6, function()
		TweenService:Create(light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
		local fade = TweenService:Create(beam, TweenInfo.new(0.8), { Transparency = 1 })
		fade.Completed:Connect(function()
			lamp:Destroy()
			beam:Destroy()
		end)
		fade:Play()
	end)
end

local function redCarpet(player: Player, seat: BasePart)
	local LENGTH, WIDTH = 12, 3
	-- Runs out from behind the seat, along the floor, away from the table.
	local flat = seat.CFrame - seat.CFrame.Position
	local behind = seat.Position + flat:VectorToWorldSpace(Vector3.new(0, 0, 1.8))
	local start = Vector3.new(behind.X, floorBelow(behind) + 0.03, behind.Z)
	local forward = flat:VectorToWorldSpace(Vector3.new(0, 0, 1))
	local along = CFrame.lookAt(start, start + forward)

	local function laid(length: number): CFrame
		return along * CFrame.new(0, 0, -length / 2)
	end
	local carpet = anchored(Vector3.new(WIDTH, 0.06, 0.1), laid(0.1), CARPET, Enum.Material.Fabric)
	local edges = {}
	for _, side in { -1, 1 } do
		local edge = anchored(
			Vector3.new(0.14, 0.08, 0.1),
			laid(0.1) * CFrame.new(side * WIDTH / 2, 0, 0),
			GOLD,
			Enum.Material.Metal
		)
		edges[side] = edge
	end
	local roll = TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(carpet, roll, { Size = Vector3.new(WIDTH, 0.06, LENGTH), CFrame = laid(LENGTH) })
		:Play()
	for side, edge in edges do
		TweenService:Create(edge, roll, {
			Size = Vector3.new(0.14, 0.08, LENGTH),
			CFrame = laid(LENGTH) * CFrame.new(side * WIDTH / 2, 0, 0),
		}):Play()
	end

	-- Camera flash once the carpet is down.
	task.delay(1.0, function()
		local head = player.Character and player.Character:FindFirstChild("Head")
		local at = if head and head:IsA("BasePart") then head else seat
		local flashAt = anchored(
			Vector3.one * 0.4,
			at.CFrame * CFrame.new(0, 0.5, -4),
			Color3.new(1, 1, 1),
			Enum.Material.Neon
		)
		local light = Instance.new("PointLight")
		light.Range = 16
		light.Brightness = 10
		light.Color = Color3.new(1, 1, 1)
		light.Parent = flashAt
		chime(at, 2.4)
		burst(at, Color3.new(1, 1, 1), 30)
		local fade = TweenService:Create(light, TweenInfo.new(0.35), { Brightness = 0 })
		TweenService:Create(flashAt, TweenInfo.new(0.35), { Transparency = 1 }):Play()
		fade.Completed:Connect(function()
			flashAt:Destroy()
		end)
		fade:Play()
	end)

	task.delay(4, function()
		local parts = { carpet, edges[-1], edges[1] }
		for _, p in parts do
			local fade = TweenService:Create(p, TweenInfo.new(0.8), { Transparency = 1 })
			fade.Completed:Connect(function()
				p:Destroy()
			end)
			fade:Play()
		end
	end)
end

local function play(userId: number, itemId: string)
	local player = Players:GetPlayerByUserId(userId)
	local seat = player and seatOf(player)
	if not seat then
		return
	end
	if itemId == "entrance_spotlight" then
		spotlight(player, seat)
	elseif itemId == "entrance_redcarpet" then
		redCarpet(player, seat)
	end
end

function Entrances.start(roomContext)
	context = roomContext
	root = Instance.new("Folder")
	root.Name = "HR_Entrances"
	root.Parent = workspace
	NetClient.on("Shop_Effect", play)
end

return Entrances
