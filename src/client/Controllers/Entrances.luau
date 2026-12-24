--!strict
-- Shop entrances, played by every client when the server sends Shop_Effect
-- (userId, entranceId) as a player takes a table seat:
--   * Spotlight: a spotlight snaps on above the seat, with a gold burst and a chime.
--   * Lightning Strike: a storm cloud gathers over the seat, a bolt hits the floor right
--     behind the chair, and sparks crawl over the chair as the smoke clears.
--   * Confetti Cannons: two gold cannons pop up behind the chair and fire paper and ribbons
--     that flutter down round the seat.
-- The bolt, the cannons and most of the paper stay behind the player, never in front of a
-- face. The lightning flashes twice and only round the seat: no flicker, no full-screen
-- white (photosensitive players). Potato mode: fewer pieces and no lights.
-- Room only (it needs the seats from RoomContext).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Sound = require(ReplicatedStorage.Shared.Config.Sound)
local GraphicsController = require(script.Parent.GraphicsController)
local RoomCamera = require(script.Parent.RoomCamera)
local SeatFx = require(script.Parent.SeatFx)
local Sfx = require(script.Parent.Sfx)

local Entrances = {}

local CHIME = "rbxasset://sounds/electronicpingshort.wav"
local GOLD = Color3.fromRGB(212, 175, 55)
local GOLD_SOFT = Color3.fromRGB(241, 210, 122)
local PURPLE = Color3.fromRGB(123, 79, 224)

local NEON = Enum.Material.Neon
local METAL = Enum.Material.Metal
local PLASTIC = Enum.Material.SmoothPlastic

local root: Folder

local function tween(item: Instance, seconds: number, goal: { [string]: any }, style: Enum.EasingStyle?)
	TweenService:Create(item, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad), goal):Play()
end

-- A folder for one entrance, gone after `seconds` whatever happens.
local function stage(name: string, seconds: number): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = root
	Debris:AddItem(folder, seconds)
	return folder
end

---------------------------------------------------------------- spotlight

local function spotlight(player: Player, seat: BasePart)
	local folder = stage("Spotlight", 5)
	local lamp = SeatFx.holder(folder, seat.CFrame * CFrame.new(0, 16, 0), Vector3.one * 0.5)
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 28
	light.Range = 24
	light.Brightness = 0
	light.Color = Color3.fromRGB(255, 232, 180)
	light.Shadows = true
	light.Parent = lamp
	-- A soft visible beam: a tall faint cylinder.
	local beam = SeatFx.part(
		folder,
		Vector3.new(15, 3.4, 3.4),
		seat.CFrame * CFrame.new(0, 8, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(255, 236, 190),
		NEON,
		Enum.PartType.Cylinder
	)
	beam.Transparency = 1
	tween(light, 0.15, { Brightness = 7 })
	tween(beam, 0.15, { Transparency = 0.88 })

	local head = player.Character and player.Character:FindFirstChild("Head")
	local at = if head and head:IsA("BasePart") then head else seat
	local sound = Instance.new("Sound")
	sound.SoundId = CHIME
	sound.Volume = 0.4 * Sound.level("entrances")
	sound.RollOffMaxDistance = 150
	sound.Parent = lamp
	sound:Play()
	local burst = SeatFx.emitter(SeatFx.holder(folder, at.CFrame), {
		Texture = SeatFx.SPARKLE,
		Rate = 0,
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(5, 9),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 3,
		Acceleration = Vector3.new(0, -3, 0),
		Size = NumberSequence.new(0.4, 0),
		Color = ColorSequence.new(GOLD),
		LightEmission = 1,
	})
	burst:Emit(50)
	task.delay(2.6, function()
		tween(light, 0.8, { Brightness = 0 })
		tween(beam, 0.8, { Transparency = 1 })
	end)
end

---------------------------------------------------------------- lightning

local BOLT_CORE = Color3.fromRGB(240, 244, 255)
local BOLT_GLOW = Color3.fromRGB(128, 116, 255)

-- Points of a jagged line from a to b: halves are pushed sideways, less each time.
local function jagged(a: Vector3, b: Vector3, rounds: number, sway: number): { Vector3 }
	local points = { a, b }
	for _ = 1, rounds do
		local finer = { points[1] }
		for i = 2, #points do
			local from, to = points[i - 1], points[i]
			local push = Vector3.new(math.random() - 0.5, (math.random() - 0.5) * 0.5, math.random() - 0.5)
			table.insert(finer, (from + to) / 2 + push * 2 * sway)
			table.insert(finer, to)
		end
		points = finer
		sway *= 0.52
	end
	return points
end

-- Draws a line of glowing pieces; its width runs from `from` to `to`.
local function draw(parent: Instance, points: { Vector3 }, from: number, to: number, glow: boolean)
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local length = (b - a).Magnitude
		if length > 0.01 then
			local width = from + (to - from) * (i - 2) / math.max(#points - 2, 1)
			local cf = CFrame.lookAt((a + b) / 2, b)
			SeatFx.part(parent, Vector3.new(width, width, length + width * 0.6), cf, BOLT_CORE, NEON)
			if glow then
				local halo = SeatFx.part(
					parent,
					Vector3.new(width * 3.2, width * 3.2, length + width),
					cf,
					BOLT_GLOW,
					NEON
				)
				halo.Transparency = 0.8
			end
		end
	end
end

local function fadeAll(folder: Instance, seconds: number)
	for _, p in folder:GetChildren() do
		if p:IsA("BasePart") then
			-- Thinner as well as fainter: see-through joints would show as bright knots.
			local thin = Vector3.new(0.01, 0.01, p.Size.Z)
			tween(p, seconds, { Size = thin, Transparency = math.max(p.Transparency, 0.3) })
		end
	end
	Debris:AddItem(folder, seconds)
end

-- One whole bolt with a few branches.
local function bolt(folder: Folder, from: Vector3, to: Vector3, potato: boolean): Folder
	local model = Instance.new("Folder")
	local trunk = jagged(from, to, if potato then 3 else 4, 1.1)
	draw(model, trunk, 0.24, 0.1, true)
	for _ = 1, if potato then 1 else 4 do
		local start = trunk[math.random(3, math.floor(#trunk * 0.7))]
		local a = math.random() * math.pi * 2
		local reach = 2 + math.random() * 2.2
		local tip = start + Vector3.new(math.cos(a) * reach, -1.5 - math.random() * 2, math.sin(a) * reach)
		draw(model, jagged(start, tip, 2, 0.6), 0.12, 0.03, false)
	end
	model.Parent = folder
	return model
end

local function lightning(_player: Player, seat: BasePart)
	local potato = GraphicsController.isPotato()
	local folder = stage("Lightning", 7)
	local cf = seat.CFrame
	local hit = (cf * CFrame.new(0, 0, 3.3)).Position
	hit = Vector3.new(hit.X, SeatFx.floorOf(seat), hit.Z)
	local sky = hit + Vector3.new(0, 13, 0)

	-- 1. The storm gathers.
	local cloud = SeatFx.holder(folder, CFrame.new(sky), Vector3.new(6, 1, 4.5))
	SeatFx.emitter(cloud, {
		Texture = SeatFx.SMOKE,
		Color = SeatFx.colors(Color3.fromRGB(74, 70, 104), Color3.fromRGB(34, 32, 52)),
		LightEmission = 0.1,
		Size = SeatFx.curve({ { 0, 1.5 }, { 1, 4 } }),
		Transparency = SeatFx.curve({ { 0, 1 }, { 0.25, 0.4 }, { 0.6, 0.55 }, { 1, 1 } }),
		Lifetime = NumberRange.new(1.6, 2.4),
		Speed = NumberRange.new(0.2, 0.8),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-25, 25),
		Rate = 0,
	}):Emit(if potato then 10 else 26)
	Sfx.play("electricArc", { at = sky, volume = 0.6 })
	for i = 1, 3 do
		task.delay(0.12 * i, function()
			local crackle = Instance.new("Folder")
			local a = sky + Vector3.new(math.random(-25, 25) / 10, -0.6, math.random(-18, 18) / 10)
			local b = sky + Vector3.new(math.random(-25, 25) / 10, -0.9, math.random(-18, 18) / 10)
			draw(crackle, jagged(a, b, 3, 0.7), 0.07, 0.04, false)
			crackle.Parent = folder
			fadeAll(crackle, 0.16)
		end)
	end
	task.wait(0.6)
	if not seat:IsDescendantOf(Workspace) then
		return
	end

	-- 2. The strike, and one weaker one straight after along a new path.
	local spot = SeatFx.holder(folder, CFrame.new(hit + Vector3.new(0, 1.5, 0)))
	local flash = Instance.new("PointLight")
	flash.Color = Color3.fromRGB(176, 170, 255)
	flash.Range = 22
	flash.Shadows = false
	flash.Brightness = 0
	flash.Parent = spot
	Sfx.play("boltWhoosh", { at = hit })
	RoomCamera.kick(0.16, 0.35)

	fadeAll(bolt(folder, sky, hit, potato), 0.32)
	if not potato then
		flash.Brightness = 4.5
		tween(flash, 0.35, { Brightness = 1.5 })
	end

	-- Sparks thrown from where it hit.
	local sparks = SeatFx.emitter(SeatFx.attachment(spot, CFrame.new(0, -1.3, 0)), {
		Texture = SeatFx.SPARKLE,
		Color = SeatFx.colors(Color3.new(1, 1, 1), Color3.fromRGB(150, 140, 255)),
		LightEmission = 1,
		Size = SeatFx.curve({ { 0, 0.32 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.5, 1.1),
		Speed = NumberRange.new(9, 17),
		SpreadAngle = Vector2.new(70, 70),
		Acceleration = Vector3.new(0, -26, 0),
		Drag = 1.2,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-0.6),
		Rate = 0,
	})
	sparks:Emit(if potato then 14 else 46)
	SeatFx.emitter(SeatFx.attachment(spot, CFrame.new(0, -1.3, 0)), {
		Texture = SeatFx.SMOKE,
		Color = SeatFx.colors(Color3.fromRGB(120, 116, 150), Color3.fromRGB(60, 58, 76)),
		LightInfluence = 0.5,
		Size = SeatFx.curve({ { 0, 0.6 }, { 1, 2.6 } }),
		Transparency = SeatFx.curve({ { 0, 0.5 }, { 1, 1 } }),
		Lifetime = NumberRange.new(1.2, 2.2),
		Speed = NumberRange.new(1.5, 4),
		SpreadAngle = Vector2.new(75, 75),
		Drag = 3,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
		Rate = 0,
	}):Emit(if potato then 5 else 14)

	-- A ring racing over the floor, and the glowing mark it leaves.
	local flat = CFrame.new(hit + Vector3.new(0, 0.04, 0)) * CFrame.Angles(0, 0, math.rad(90))
	local ring =
		SeatFx.part(folder, Vector3.new(0.03, 0.8, 0.8), flat, BOLT_GLOW, NEON, Enum.PartType.Cylinder)
	ring.Transparency = 0.35
	tween(ring, 0.5, { Size = Vector3.new(0.03, 8, 8), Transparency = 1 })
	local mark = Instance.new("Folder")
	for i = 1, if potato then 4 else 8 do
		local a = i / (if potato then 4 else 8) * math.pi * 2 + math.random() * 0.5
		local reach = 0.8 + math.random() * 1.1
		local tip = hit + Vector3.new(math.cos(a) * reach, 0, math.sin(a) * reach)
		local crack = jagged(hit, tip, 2, 0.18)
		for k, point in crack do
			crack[k] = Vector3.new(point.X, hit.Y + 0.04, point.Z)
		end
		draw(mark, crack, 0.09, 0.03, false)
	end
	mark.Parent = folder
	for _, p in mark:GetChildren() do
		(p :: BasePart).Color = BOLT_GLOW
	end
	task.delay(0.9, fadeAll, mark, 1.6)

	task.wait(0.22)
	fadeAll(bolt(folder, sky, hit, potato), 0.4)
	if not potato then
		flash.Brightness = 3
		tween(flash, 1.2, { Brightness = 0 })
	end

	-- 3. Left-over charge crawls round the outside of the chair.
	Sfx.play("electricArc", { at = hit, volume = 0.8 })
	for i = 1, if potato then 3 else 9 do
		task.delay(0.1 + i * 0.14, function()
			if not folder.Parent then
				return
			end
			local arc = Instance.new("Folder")
			local function onChair(): Vector3
				local a = math.rad(math.random(-85, 85))
				local y = -1.2 + math.random() * 3.6
				return (cf * CFrame.new(2.6 * math.sin(a), y, 2.15 * math.cos(a))).Position
			end
			local from = onChair()
			local to = onChair()
			if (to - from).Magnitude > 2.6 then
				to = from + (to - from).Unit * 2.6
			end
			draw(arc, jagged(from, to, 3, 0.4), 0.06, 0.03, false)
			arc.Parent = folder
			fadeAll(arc, 0.18)
		end)
	end
end

---------------------------------------------------------------- confetti

local PAPER = {
	GOLD,
	GOLD_SOFT,
	PURPLE,
	Color3.fromRGB(176, 140, 255),
	Color3.fromRGB(250, 246, 236),
	Color3.fromRGB(232, 92, 146),
}
local GRAVITY = Vector3.new(0, -9, 0)
local LAND_AFTER = 7 -- seconds until the last paper is gone

type Bit = {
	part: Part,
	at: Vector3,
	speed: Vector3,
	drag: number,
	spin: Vector3,
	phase: number,
	floor: number,
	landed: number?,
}

-- Paper that shoots out, slows down, then rocks and tumbles down like paper does.
local function flutter(folder: Folder, bits: { Bit })
	local began = os.clock()
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		local t = os.clock() - began
		if t > LAND_AFTER or not folder.Parent then
			connection:Disconnect()
			return
		end
		dt = math.min(dt, 0.05)
		local parts, frames = {}, {}
		for _, bit in bits do
			if not bit.landed then
				bit.speed += GRAVITY * dt
				bit.speed *= math.exp(-bit.drag * dt)
				local rock = t * 3.2 + bit.phase
				bit.at += (bit.speed + Vector3.new(math.sin(rock), 0, math.cos(rock * 0.8)) * 0.9) * dt
				local turn = CFrame.Angles(bit.spin.X * t, bit.spin.Y * t, bit.spin.Z * t)
				if bit.at.Y <= bit.floor then
					bit.landed = t
					bit.at = Vector3.new(bit.at.X, bit.floor, bit.at.Z)
					turn = CFrame.Angles(0, bit.phase, 0)
					TweenService:Create(
						bit.part,
						TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 1),
						{ Transparency = 1 }
					):Play()
				end
				table.insert(parts, bit.part)
				table.insert(frames, CFrame.new(bit.at) * turn)
			end
		end
		if #parts > 0 then
			Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

local function confetti(_player: Player, seat: BasePart)
	local potato = GraphicsController.isPotato()
	local folder = stage("Confetti", LAND_AFTER + 1)
	local cf = seat.CFrame
	local floor = SeatFx.floorOf(seat)
	local down = floor - cf.Position.Y

	-- 1. Two gold cannons pop up behind the chair, leaning outwards.
	local cannons = {}
	for _, side in { -1, 1 } do
		local rest = cf
			* CFrame.new(side * 2.5, down + 0.7, 2.3)
			* CFrame.Angles(math.rad(14), 0, side * math.rad(-20))
		local model = Instance.new("Model")
		local upright = CFrame.Angles(0, 0, math.rad(90))
		local function ring(y: number, size: Vector3, color: Color3, material: Enum.Material)
			return SeatFx.part(
				model,
				size,
				rest * CFrame.new(0, y, 0) * upright,
				color,
				material,
				Enum.PartType.Cylinder
			)
		end
		local barrel = ring(0, Vector3.new(1.5, 0.72, 0.72), PURPLE, PLASTIC)
		ring(0.72, Vector3.new(0.16, 0.9, 0.9), GOLD, METAL)
		ring(0.1, Vector3.new(0.12, 0.8, 0.8), GOLD, METAL)
		ring(-0.7, Vector3.new(0.2, 0.86, 0.86), GOLD, METAL)
		ring(0.79, Vector3.new(0.04, 0.6, 0.6), Color3.fromRGB(20, 16, 28), PLASTIC)
		model.PrimaryPart = barrel
		model.Parent = folder
		local lift = Instance.new("NumberValue")
		local function place()
			-- lift 0 = under the floor, 1 = standing
			model:PivotTo((rest + Vector3.new(0, (lift.Value - 1) * 1.9, 0)) * upright)
		end
		lift.Changed:Connect(place)
		lift.Parent = folder
		place()
		tween(lift, 0.35, { Value = 1 }, Enum.EasingStyle.Back)
		table.insert(cannons, { rest = rest, lift = lift, side = side })
	end
	task.wait(0.5)

	-- 2. Bang, bang. A warm light lets the paper glitter in the dark room.
	if not potato then
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 226, 190)
		glow.Range = 16
		glow.Brightness = 2.2
		glow.Shadows = false
		glow.Parent = SeatFx.holder(folder, cf * CFrame.new(0, 5.5, 3))
		TweenService:Create(
			glow,
			TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 2),
			{ Brightness = 0 }
		):Play()
	end
	local bits: { Bit } = {}
	local each = if potato then 22 else 80
	for index, cannon in cannons do
		local muzzle = (cannon.rest * CFrame.new(0, 0.95, 0)).Position
		local aim = cannon.rest.UpVector
		Sfx.play("confettiPuff", { at = muzzle, speed = if index == 1 then 1 else 1.12 })
		tween(cannon.lift, 0.07, { Value = 0.8 })
		task.delay(0.08, tween, cannon.lift, 0.3, { Value = 1 }, Enum.EasingStyle.Back)
		local spot = SeatFx.holder(folder, CFrame.lookAt(muzzle, muzzle + aim))
		SeatFx.emitter(spot, {
			Texture = SeatFx.SPARKLE,
			Color = SeatFx.colors(Color3.fromRGB(255, 246, 214), GOLD_SOFT),
			LightEmission = 1,
			Size = SeatFx.curve({ { 0, 0.5 }, { 1, 0 } }),
			Lifetime = NumberRange.new(0.3, 0.7),
			Speed = NumberRange.new(10, 20),
			EmissionDirection = Enum.NormalId.Front,
			SpreadAngle = Vector2.new(20, 20),
			Drag = 5,
			Rate = 0,
		}):Emit(if potato then 8 else 24)
		SeatFx.emitter(spot, {
			Texture = SeatFx.SMOKE,
			Color = SeatFx.colors(Color3.fromRGB(236, 226, 246)),
			LightInfluence = 0.6,
			Size = SeatFx.curve({ { 0, 0.5 }, { 1, 1.9 } }),
			Transparency = SeatFx.curve({ { 0, 0.55 }, { 1, 1 } }),
			Lifetime = NumberRange.new(0.5, 1),
			Speed = NumberRange.new(4, 9),
			EmissionDirection = Enum.NormalId.Front,
			SpreadAngle = Vector2.new(14, 14),
			Drag = 5,
			Rotation = NumberRange.new(0, 360),
			Rate = 0,
		}):Emit(if potato then 3 else 8)

		for i = 1, each do
			local wide = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5)
			local out = (aim + wide * 0.85).Unit
			local long = 0.2 + math.random() * 0.14
			local paper = SeatFx.part(
				folder,
				if i % 5 == 0 then Vector3.new(0.24, 0.02, 0.24) else Vector3.new(0.14, 0.02, long),
				CFrame.new(muzzle),
				PAPER[i % #PAPER + 1],
				PLASTIC
			)
			table.insert(bits, {
				part = paper,
				at = muzzle,
				speed = out * (13 + math.random() * 15),
				drag = 2.6 + math.random() * 1.2,
				spin = Vector3.new(math.random(-9, 9), math.random(-5, 5), math.random(-9, 9)),
				phase = math.random() * 6.3,
				floor = floor + 0.03 + math.random() * 0.02,
			})
		end

		-- Paper ribbons curling through the air.
		for i = 1, if potato then 1 else 4 do
			local out = (aim + Vector3.new(math.random() - 0.5, 0.2, math.random() - 0.5) * 0.8).Unit
			local head = SeatFx.holder(folder, CFrame.new(muzzle), Vector3.one * 0.05)
			local tail = Instance.new("Trail")
			tail.Attachment0 = SeatFx.attachment(head, CFrame.new(0, 0.1, 0))
			tail.Attachment1 = SeatFx.attachment(head, CFrame.new(0, -0.1, 0))
			tail.Color = ColorSequence.new(PAPER[(i + index) % #PAPER + 1])
			tail.LightInfluence = 0.4
			tail.Lifetime = 0.8
			tail.MinLength = 0.03
			tail.Parent = head
			table.insert(bits, {
				part = head,
				at = muzzle,
				speed = out * (18 + math.random() * 8),
				drag = 2.2,
				spin = Vector3.new(11, 7, 9),
				phase = math.random() * 6.3,
				floor = floor + 0.05,
			})
		end
		if index == 1 then
			-- Paper from the first cannon is in the air while the second one fires.
			task.wait(0.16)
			flutter(folder, bits)
			bits = {}
		end
	end
	flutter(folder, bits)

	-- 3. The cannons sink away again.
	task.wait(1.1)
	for _, cannon in cannons do
		tween(cannon.lift, 0.45, { Value = -0.2 })
	end
end

----------------------------------------------------------------

local ENTRANCES: { [string]: (Player, BasePart) -> () } = {
	entrance_spotlight = spotlight,
	entrance_lightning = lightning,
	entrance_confetti = confetti,
}

local function play(userId: number, itemId: string)
	local entrance = ENTRANCES[itemId]
	local player = Players:GetPlayerByUserId(userId)
	local seat = player and SeatFx.seatOf(player)
	if entrance and player and seat then
		entrance(player, seat)
	end
end

function Entrances.start()
	root = Instance.new("Folder")
	root.Name = "HR_Entrances"
	root.Parent = Workspace
	NetClient.on("Shop_Effect", play)
end

return Entrances
