--!strict
-- Meltdown's reactor: a round of slices with a gold rim, a round plate in the middle for the
-- pile, and a spark that runs along the rim and drops onto a slice. A slice is cool purple
-- until it melts. Knows nothing about the match; MeltdownTable tells it what happens.

local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)

local MeltWheel = {}

MeltWheel.TOP = 0.2 -- the height of the slices and the plate above the table
MeltWheel.RADIUS = 4.4

local PLATE = 1.75 -- radius of the middle
local SLICES_END = 3.7
local RAIL = 4.02 -- where the spark runs
local REST = 2.75 -- where it lies on a slice
local GAP = 0.05 -- between two slices
local SPARK = 0.42
local TAU = math.pi * 2

local COOL = { Theme.Color.PurpleDeep, Theme.Color.Purple:Lerp(Theme.Color.PurpleDeep, 0.45) }
local HOT = Color3.fromRGB(255, 88, 24)
local BLACK = Color3.fromRGB(18, 16, 22)
local SPARK_COLOR = Color3.fromRGB(150, 230, 255)

export type Wheel = {
	melt: (self: Wheel, slice: number, now: boolean?) -> BasePart?,
	cool: (self: Wheel) -> (),
	spin: (self: Wheel, slice: number, off: number, start: number, time: number) -> (),
	rest: (self: Wheel, slice: number) -> (),
	step: (self: Wheel, now: number) -> number?,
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
	local model = Instance.new("Model")
	model.Name = "Reactor"
	model.Parent = parent
	local each = TAU / count
	local slices: { { parts: { BasePart }, hot: boolean } } = {}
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
	disc("Rim", MeltWheel.RADIUS, 0.1, Theme.Color.Gold, Enum.Material.Metal)
	disc("Rail", MeltWheel.RADIUS - 0.12, 0.13, BLACK)
	disc("Ring", SLICES_END + 0.1, 0.16, Theme.Color.Gold, Enum.Material.Metal)
	disc("Bed", SLICES_END + 0.02, 0.17, BLACK)
	disc("PlateRim", PLATE + 0.08, MeltWheel.TOP + 0.01, Theme.Color.Gold, Enum.Material.Metal)
	local plate = disc("Plate", PLATE, MeltWheel.TOP + 0.03, BLACK)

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
			wedge.Size = Vector3.new(0.06, wide * scale, (long - start) * scale)
			local centre = direction * (long + start) / 2 + along * wide / 2
			wedge.CFrame = middle
				* CFrame.fromMatrix(
					centre * scale + Vector3.new(0, MeltWheel.TOP - 0.03, 0),
					along:Cross(direction),
					along,
					direction
				)
			base(wedge, `Slice{i}`, COOL[i % 2 + 1], model)
			table.insert(parts, wedge)
		end
		slices[i] = { parts = parts, hot = false }
	end

	local spark = Instance.new("Part")
	spark.Shape = Enum.PartType.Ball
	spark.Size = Vector3.one * SPARK * scale
	base(spark, "Spark", SPARK_COLOR, model)
	spark.Material = Enum.Material.Neon
	local light = Instance.new("PointLight")
	light.Color = SPARK_COLOR
	light.Range = 5
	light.Brightness = 2
	light.Parent = spark
	local function tip(z: number): Attachment
		local at = Instance.new("Attachment")
		at.Position = Vector3.new(0, z, 0)
		at.Parent = spark
		return at
	end
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = tip(SPARK * 0.35), tip(-SPARK * 0.35)
	trail.Color = ColorSequence.new(SPARK_COLOR, Theme.Color.PurpleSoft)
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.LightEmission = 0.8
	trail.Lifetime = 0.28
	trail.FaceCamera = true
	trail.Parent = spark

	-- `drop`: 0 on the rail, 1 lying on a slice.
	local function put(a: number, drop: number)
		angle = a
		local radius = RAIL + (REST - RAIL) * drop
		local height = MeltWheel.TOP + SPARK / 2 + math.sin(drop * math.pi) * 0.3
		spark.CFrame = middle * CFrame.new(out(a) * radius * scale + Vector3.new(0, height, 0))
	end
	put(math.random() * TAU, 0)

	local wheel = { plate = plate, spark = spark } :: any

	-- Returns the slice's part to play effects on; nil when it had melted already.
	function wheel.melt(_, slice: number, now: boolean?): BasePart?
		local own = slices[slice]
		if own.hot then
			return nil
		end
		own.hot = true
		for _, part in own.parts do
			part.Material = Enum.Material.Neon
			if now then
				part.Color = HOT
			else
				part.Color = Color3.fromRGB(255, 236, 190)
				TweenService:Create(part, TweenInfo.new(0.7), { Color = HOT }):Play()
			end
		end
		return own.parts[1]
	end

	-- Every slice is cool again and the spark is back on the rail.
	function wheel.cool(_)
		for i, own in slices do
			own.hot = false
			for _, part in own.parts do
				part.Material = Enum.Material.SmoothPlastic
				TweenService:Create(part, TweenInfo.new(0.5), { Color = COOL[i % 2 + 1] }):Play()
			end
		end
		ride = nil
		put(angle, 0)
	end

	-- Sends the spark round from server time `start`, to lie on `slice` after `time` seconds.
	function wheel.spin(_, slice: number, off: number, start: number, time: number)
		local goal = (slice - 0.5 + off / 2) * each
		local turns = if time > 2.5 then 3 else 2
		local from = angle % TAU
		ride = { from = from, to = from + turns * TAU + (goal - from) % TAU, start = start, time = time }
	end

	function wheel.rest(_, slice: number)
		ride = nil
		put((slice - 0.5) * each, 1)
	end

	-- Every frame. Returns the slice the spark has just come to, if any.
	function wheel.step(_, now: number): number?
		if not ride then
			return nil
		end
		local t = math.clamp((now - ride.start) / ride.time, 0, 1)
		local eased = 1 - (1 - t) ^ 2.6
		local drop = math.clamp((t - 0.86) / 0.14, 0, 1)
		put(ride.from + (ride.to - ride.from) * eased, drop * drop * (3 - 2 * drop))
		if t >= 1 then
			ride = nil
		end
		local slice = math.floor(angle % TAU / each) + 1
		if slice ~= lastSlice then
			lastSlice = slice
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
