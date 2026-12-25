--!strict
-- Meltdown's reactor: a round of slices with a gold rim, a round plate in the middle for the
-- pile, and a spark that runs along the rim and drops onto a slice, which lights up as it
-- passes. The colours are the room's (Config/RoomThemes), so a melted slice must never be told
-- by its colour alone: it sinks between the others, burns, throws embers and has a cross on it.
-- Knows nothing about the match; MeltdownTable tells it what happens.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoomThemes = require(ReplicatedStorage.Shared.Config.RoomThemes)

local MeltWheel = {}

local TOP = 0.2 -- of a melted slice, above the table
local SINK = 0.16 -- how far a slice goes down when it melts
MeltWheel.TOP = TOP + SINK + 0.03 -- of the plate in the middle
MeltWheel.RADIUS = 5.88 -- covers the ring on the felt, all the way to everyone's cards

local PLATE = 2 -- radius of the middle
local SLICES_END = 5.05
local RAIL = 5.42 -- where the spark runs
local REST = 3.6 -- where it lies on a slice
local GAP = 0.05 -- between two slices
local SPARK = 0.56
local THICK = 0.2 -- a slice; a cool one stands this much out of the bed
local GLOW = 0.28 -- seconds a slice stays lit behind the spark
local TAU = math.pi * 2

local CROSS = Color3.fromRGB(20, 10, 14) -- dark on a burning slice, whatever the room
local WHITE_HOT = Color3.fromRGB(255, 236, 190)

type Slice = {
	parts: { BasePart },
	home: { CFrame }, -- where they are while it is cool
	hot: boolean,
	heat: number, -- 1 = white hot, down to 0
	lit: number, -- by the spark, 1 down to 0
	base: Color3, -- while it is cool
	cross: { BasePart },
	embers: ParticleEmitter,
}
export type Wheel = {
	melt: (self: Wheel, slice: number, now: boolean?) -> BasePart?,
	cool: (self: Wheel) -> (),
	spin: (self: Wheel, slice: number, off: number, start: number, time: number) -> (),
	rest: (self: Wheel, slice: number) -> (),
	step: (self: Wheel, now: number) -> number?,
	flare: (self: Wheel, slice: number, seconds: number) -> (),
	destroy: (self: Wheel) -> (),
	plate: BasePart,
	spark: BasePart,
}

local function base(part: BasePart, name: string, color: Color3, parent: Instance)
	part.Name = name
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
end

-- `middle`: the reactor's middle on the table, up is up. `scale`: 1 on a table of usual size.
function MeltWheel.new(parent: Instance, middle: CFrame, scale: number, count: number): Wheel
	local look = RoomThemes.current().wheel
	local model = Instance.new("Model")
	model.Name = "Reactor"
	model.Parent = parent
	local each = TAU / count
	local slices: { Slice } = {}
	local ember = look.hot:Lerp(Color3.new(0, 0, 0), 0.3) -- a burning slice at its darkest
	local hotCount = 0
	local before = 0 -- the last frame's time
	local flicker = 0
	local ride: { from: number, to: number, start: number, time: number }? = nil
	local angle, lastSlice = 0, 0

	local function disc(
		name: string,
		radius: number,
		top: number,
		color: Color3,
		material: Enum.Material?
	): BasePart
		local part: Part = nil :: any
		-- Roblox draws a cylinder with few sides on lower graphics; three of them, each turned a
		-- little further, make a rounder edge.
		for i = 1, 3 do
			part = Instance.new("Part")
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(top, radius * 2 * scale, radius * 2 * scale)
			part.CFrame = middle
				* CFrame.new(0, top / 2, 0)
				* CFrame.Angles(0, math.rad(i * 5), 0)
				* CFrame.Angles(0, 0, math.pi / 2)
			base(part, name, color, model)
			part.Material = material or Enum.Material.SmoothPlastic
		end
		return part
	end
	disc("Rim", MeltWheel.RADIUS, 0.1, look.rim, Enum.Material.Metal)
	disc("Rail", MeltWheel.RADIUS - 0.12, 0.13, look.base)
	disc("Ring", SLICES_END + 0.1, 0.16, look.rim, Enum.Material.Metal)
	disc("Bed", SLICES_END + 0.02, 0.17, look.base)
	disc("PlateRim", PLATE + 0.08, MeltWheel.TOP - 0.02, look.rim, Enum.Material.Metal)
	local plate = disc("Plate", PLATE, MeltWheel.TOP, look.base)

	-- Out from the middle at `a`, seen from above; angle 0 is to the right, and up is away.
	local function out(a: number): Vector3
		return Vector3.new(math.cos(a), 0, -math.sin(a))
	end

	-- A slice is a triangle from near the middle to the rim, made of two wedges back to back.
	local long = (SLICES_END - GAP) * math.cos(each / 2)
	local start = GAP / math.sin(each / 2) / 2 -- so that its sides stay clear of its neighbours'
	for i = 1, count do
		local direction = out((i - 0.5) * each)
		local parts: { BasePart } = {}
		for _, side in { 1, -1 } do
			local along = Vector3.new(-direction.Z, 0, direction.X) * side
			local wide = (long - start) * math.tan(each / 2)
			local wedge = Instance.new("WedgePart")
			wedge.Size = Vector3.new(THICK, wide * scale, (long - start) * scale)
			local centre = direction * (long + start) / 2 + along * wide / 2
			wedge.CFrame = middle
				* CFrame.fromMatrix(
					centre * scale + Vector3.new(0, TOP + SINK - THICK / 2, 0),
					along:Cross(direction),
					along,
					direction
				)
			base(wedge, `Slice{i}`, look.cool[i % 2 + 1], model)
			table.insert(parts, wedge)
		end
		local cross: { BasePart } = {}
		for _, lean in { -1, 1 } do
			local bar = Instance.new("Part")
			bar.Size = Vector3.new(0.17, 0.05, math.min(1.5, REST * each * 0.95)) * scale
			bar.CFrame = middle
				* CFrame.new(direction * (SLICES_END - 0.95) * scale + Vector3.new(0, TOP + 0.01, 0))
				* CFrame.Angles(0, (i - 0.5) * each + lean * math.pi / 4, 0)
			base(bar, `Cross{i}`, CROSS, model)
			bar.Transparency = 1
			table.insert(cross, bar)
		end
		local embers = Instance.new("ParticleEmitter")
		embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		embers.Rate = 0
		embers.Lifetime = NumberRange.new(0.7, 1.5)
		embers.Speed = NumberRange.new(1, 2.6)
		embers.SpreadAngle = Vector2.new(18, 18)
		embers.EmissionDirection = Enum.NormalId.Top
		embers.Size = NumberSequence.new(0.24, 0)
		embers.Color = ColorSequence.new(WHITE_HOT, look.hot)
		embers.LightEmission = 1
		embers.Parent = cross[1]
		slices[i] = {
			parts = parts,
			home = { parts[1].CFrame, parts[2].CFrame },
			hot = false,
			heat = 0,
			lit = 0,
			base = look.cool[i % 2 + 1],
			cross = cross,
			embers = embers,
		}
	end

	local spark = Instance.new("Part")
	spark.Shape = Enum.PartType.Ball
	spark.Size = Vector3.one * SPARK * scale
	base(spark, "Spark", look.spark, model)
	spark.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = look.spark
	light.Range = 7
	light.Brightness = 3
	light.Parent = spark
	local function tip(z: number): Attachment
		local at = Instance.new("Attachment")
		at.Position = Vector3.new(0, z, 0)
		at.Parent = spark
		return at
	end
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = tip(SPARK * 0.35), tip(-SPARK * 0.35)
	trail.Color = ColorSequence.new(look.spark, look.trail)
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.LightEmission = 0.8
	trail.Lifetime = 0.4
	trail.FaceCamera = true
	trail.Parent = spark

	-- `drop`: 0 on the rail, 1 lying on a slice.
	local function put(a: number, drop: number)
		angle = a
		local radius = RAIL + (REST - RAIL) * drop
		local height = TOP + SINK * drop + SPARK / 2 + math.sin(drop * math.pi) * 0.4
		spark.CFrame = middle * CFrame.new(out(a) * radius * scale + Vector3.new(0, height, 0))
	end
	put(math.random() * TAU, 0)

	-- The reactor's own light, stronger with every melted slice.
	local core = Instance.new("PointLight")
	core.Color = look.hot
	core.Range = 12 * scale
	core.Brightness = 0
	core.Parent = plate

	local function setHot(count: number)
		hotCount = count
		core.Brightness = 2.4 * count / #slices
	end

	-- Sinks a slice or brings it up again, and shows or hides its cross.
	local function setMelted(own: Slice, melted: boolean, time: number)
		own.hot = melted
		own.embers.Rate = if melted then 3 else 0
		local info = TweenInfo.new(time, Enum.EasingStyle.Quad)
		for k, part in own.parts do
			part.Material = if melted then Enum.Material.Neon else Enum.Material.SmoothPlastic
			local home = own.home[k]
			TweenService:Create(part, info, {
				CFrame = if melted then home - middle.UpVector * SINK else home,
			}):Play()
		end
		for _, bar in own.cross do
			TweenService:Create(bar, info, { Transparency = if melted then 0 else 1 }):Play()
		end
	end

	local wheel = { plate = plate, spark = spark } :: any

	-- Returns the slice's part to play effects on; nil when it had melted already.
	function wheel.melt(_, slice: number, now: boolean?): BasePart?
		local own = slices[slice]
		if own.hot then
			return nil
		end
		own.heat = if now then 0 else 1
		setMelted(own, true, if now then 0 else 0.3)
		setHot(hotCount + 1)
		return own.parts[1]
	end

	-- Every slice is cool again and the spark is back on the rail.
	function wheel.cool(_)
		for _, own in slices do
			own.heat, own.lit = 0, 0
			setMelted(own, false, 0.5)
			for _, part in own.parts do
				TweenService:Create(part, TweenInfo.new(0.5), { Color = own.base }):Play()
			end
		end
		setHot(0)
		ride = nil
		put(angle, 0)
	end

	-- Sends the spark round from server time `start`, to lie on `slice` after `time` seconds.
	function wheel.spin(_, slice: number, off: number, start: number, time: number)
		local goal = (slice - 0.5 + off / 2) * each
		local turns = if time > 2.5 then 5 else 3
		local from = angle % TAU
		ride = { from = from, to = from + turns * TAU + (goal - from) % TAU, start = start, time = time }
	end

	function wheel.rest(_, slice: number)
		ride = nil
		put((slice - 0.5) * each, 1)
	end

	-- A slice glares white and cools off again.
	function wheel.flare(_, slice: number, seconds: number)
		local own = slices[slice]
		own.heat = math.max(own.heat, seconds / 0.7)
	end

	-- The burning slices flicker, faster and brighter the more there are; the others light up
	-- for a moment when the spark comes past.
	local function paint(now: number)
		local dt = math.clamp(now - before, 0, 0.1)
		before = now
		flicker += dt * (2 + hotCount / #slices * 9)
		for i, own in slices do
			if own.hot then
				own.heat = math.max(own.heat - dt / 0.7, 0)
				local beat = 0.5 + 0.5 * math.sin(flicker + i * 1.7)
				local color = ember:Lerp(look.hot, beat):Lerp(WHITE_HOT, math.min(own.heat, 1) * 0.3)
				for _, part in own.parts do
					part.Color = color
				end
			elseif own.lit > 0 then
				own.lit = math.max(own.lit - dt / GLOW, 0)
				for _, part in own.parts do
					part.Color = own.base:Lerp(look.spark, own.lit * 0.75)
				end
			end
		end
	end

	-- Every frame. Returns the slice the spark has just come to, if any.
	function wheel.step(_, now: number): number?
		paint(now)
		if not ride then
			return nil
		end
		local t = math.clamp((now - ride.start) / ride.time, 0, 1)
		local eased = 1 - (1 - t) ^ 3.4 -- off like a shot, then creeping from slice to slice
		local drop = math.clamp((t - 0.86) / 0.14, 0, 1)
		put(ride.from + (ride.to - ride.from) * eased, drop * drop * (3 - 2 * drop))
		if t >= 1 then
			ride = nil
		end
		local slice = math.floor(angle % TAU / each) + 1
		if slice ~= lastSlice then
			lastSlice = slice
			slices[slice].lit = 1
			return slice
		end
		return nil
	end

	function wheel.destroy(_)
		model:Destroy()
	end

	return wheel
end

return MeltWheel
