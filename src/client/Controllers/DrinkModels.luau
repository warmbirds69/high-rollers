--!strict
-- The chip shop's drinks as 3D models: the cup, box or can comes from Shared/Models/Drinks (made by
-- tools/models/drinks), the liquid is added here so it can slosh and drain.
--
--   local drink = DrinkModels.build("drink_soda", 1.4)
--   drink.model.Parent = workspace
--   DrinkModels.place(drink, cframe)     -- bottom middle of the drink, label facing -Z
--   DrinkModels.pour(drink, dt)          -- each frame: eases the level to drink.target
--
-- Everything is soda or grape juice, says so on the label and is shaped like it: a cup with a
-- lid and straw, a juice box, a can (Roblox allows anything like alcohol only in 18+ games).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DrinkModels = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local ICE, ICE_SIZE = Color3.fromRGB(214, 236, 255), 0.25
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is X; this stands it up

-- Measurements of each drink before scaling (tools/models/drinks.py).
export type Spec = {
	scale: number, -- how big it is held and served
	height: number, -- of the opening, or of the straw's tip
	lip: number, -- from the middle to the edge or straw tip you drink from
	straw: boolean?, -- sipped through a straw: it stays nearly upright
	grip: Vector3, -- where the right hand goes
	bottom: number, -- the liquid: its lowest point, length and radius
	length: number,
	radius: number,
	liquid: Color3,
	surface: Color3,
	sealed: boolean?, -- a box or can: the liquid can't be seen
	ice: number, -- cubes floating on top
	bubbles: number, -- a second
}

local SPECS: { [string]: Spec } = {
	-- A cup with a lid and a straw: the soda and its ice show through the side.
	drink_soda = {
		scale = 1.35,
		height = 2.38,
		lip = 0.47,
		straw = true,
		grip = Vector3.new(0.3, 0.8, 0.56),
		bottom = 0.46,
		length = 1,
		radius = 0.465,
		liquid = Color3.fromRGB(110, 50, 20),
		surface = Color3.fromRGB(150, 84, 44),
		ice = 3,
		bubbles = 6,
	},
	-- A juice box with a straw.
	drink_grape = {
		scale = 1.25,
		height = 2.19,
		lip = 0.43,
		straw = true,
		grip = Vector3.new(0.3, 0.7, 0.42),
		bottom = 0.1,
		length = 1.3,
		radius = 0.3,
		liquid = Color3.fromRGB(116, 44, 178),
		surface = Color3.fromRGB(214, 180, 255),
		sealed = true,
		ice = 0,
		bubbles = 0,
	},
	-- A little can of orange soda.
	drink_fizz = {
		scale = 1.15,
		height = 0.8,
		lip = 0.22,
		grip = Vector3.new(0.12, 0.4, 0.32),
		bottom = 0.1,
		length = 0.6,
		radius = 0.2,
		liquid = Color3.fromRGB(255, 140, 40),
		surface = Color3.fromRGB(255, 214, 160),
		sealed = true,
		ice = 0,
		bubbles = 0,
	},
}

export type Drink = {
	id: string,
	spec: Spec,
	scale: number,
	model: Model,
	root: BasePart,
	liquid: BasePart,
	surface: BasePart,
	ice: { BasePart },
	bubbles: ParticleEmitter,
	fill: number,
	target: number,
	rate: number, -- fill per second while draining
}

local function cylinder(name: string, color: Color3, parent: Instance): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Cylinder
	p.Color = color
	-- Opaque: Roblox doesn't draw see-through parts behind other see-through ones.
	p.Material = Enum.Material.SmoothPlastic
	p.Reflectance = 0.04
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Parent = parent
	return p
end

function DrinkModels.has(id: string): boolean
	return SPECS[id] ~= nil
end

function DrinkModels.build(id: string, scale: number?): Drink?
	local spec = SPECS[id]
	local folder = ReplicatedStorage.Shared:FindFirstChild("Models")
	local drinks = folder and folder:FindFirstChild("Drinks")
	local source = drinks and drinks:FindFirstChild(id)
	if not (spec and source and source:IsA("Model")) then
		warn(`[HR:Drinks] no model for {id}`)
		return nil
	end
	local size = scale or spec.scale
	local model = source:Clone()
	model.Name = "HR_Glass"
	-- Set by name: a live Rojo sync can leave PrimaryPart empty on models from .rbxm files.
	local root = model:FindFirstChild("Root") :: BasePart
	model.PrimaryPart = root
	model:ScaleTo(size)
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p ~= root then
			local weld = Instance.new("Weld")
			weld.Part0 = root
			weld.Part1 = p
			weld.C0 = root.CFrame:ToObjectSpace(p.CFrame)
			weld.Parent = p
			p.Anchored = false
		end
	end
	local liquid = cylinder("Liquid", spec.liquid, model)
	local surface = cylinder("Surface", spec.surface, model)
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Texture = SPARKLE
	bubbles.Rate = spec.bubbles
	bubbles.Lifetime = NumberRange.new(0.4, 0.8)
	bubbles.Speed = NumberRange.new(0.5, 1.1)
	bubbles.SpreadAngle = Vector2.new(12, 12)
	bubbles.EmissionDirection = Enum.NormalId.Right -- up, on an upright cylinder
	bubbles.Size = NumberSequence.new(0.09, 0)
	bubbles.Color = ColorSequence.new(spec.surface)
	bubbles.LightEmission = 0.8
	bubbles.Parent = surface
	local ice: { BasePart } = {}
	for i = 1, spec.ice do
		local cube = cylinder(`Ice{i}`, ICE, model) :: Part
		cube.Shape = Enum.PartType.Block
		cube.Size = Vector3.one * ICE_SIZE * size
		ice[i] = cube
	end
	local drink: Drink = {
		id = id,
		spec = spec,
		scale = size,
		model = model,
		root = root,
		liquid = liquid,
		surface = surface,
		ice = ice,
		bubbles = bubbles,
		fill = 1,
		target = 1,
		rate = 0.3,
	}
	DrinkModels.pour(drink, 0)
	return drink
end

function DrinkModels.place(drink: Drink, cframe: CFrame)
	drink.root.CFrame = cframe
end

-- A point on the drink (in its unscaled space) in the world.
function DrinkModels.point(drink: Drink, at: Vector3): Vector3
	return drink.root.CFrame * (at * drink.scale)
end

-- Puts the ice round the middle of the cup, `y` up from the bottom of the liquid.
local function floatIce(drink: Drink, bottom: CFrame, y: number)
	for i, cube in drink.ice do
		local a = i * math.pi * 2 / #drink.ice
		local out = drink.spec.radius * drink.scale * 0.52
		cube.CFrame = bottom
			* CFrame.new(math.sin(a) * out, y, math.cos(a) * out)
			* CFrame.Angles(0.5 * i, a, 0.35)
	end
end

-- Draws the liquid where the drink is now: it runs towards the mouth as the drink tips up,
-- its top stays level, and its level eases down to `target`.
function DrinkModels.pour(drink: Drink, dt: number)
	local spec, scale = drink.spec, drink.scale
	if drink.fill > drink.target then
		drink.fill = math.max(drink.target, drink.fill - drink.rate * dt)
	else
		drink.fill = drink.target
	end
	local bottom = drink.root.CFrame * CFrame.new(0, spec.bottom * scale, 0)
	local tilt = math.deg(math.acos(math.clamp(bottom.UpVector.Y, -1, 1)))
	local toMouth = math.clamp((tilt - 25) / 70, 0, 1) -- 0 upright .. 1 tipped right up
	local full = spec.length * scale
	local length = full * drink.fill
	local empty = spec.sealed or length < 0.03
	drink.liquid.Transparency = if empty then 1 else 0
	drink.surface.Transparency = if empty then 1 else 0
	drink.bubbles.Enabled = not empty and tilt < 40
	if empty then
		-- Kept with the glass, so nothing is left behind.
		drink.liquid.CFrame = bottom
		drink.surface.CFrame = bottom
		floatIce(drink, bottom, ICE_SIZE * scale / 2) -- the ice is left at the bottom
		return
	end
	local wide = spec.radius * 2 * scale
	local centre = length / 2 + (full - length) * toMouth
	drink.liquid.Size = Vector3.new(length, wide, wide)
	drink.liquid.CFrame = bottom * CFrame.new(0, centre, 0) * UPRIGHT
	-- The lighter layer on top sits inside the cup, on whichever end of the liquid is higher.
	local thick = math.min(0.05 * scale, length)
	local up = if bottom.UpVector.Y >= 0 then 1 else -1
	drink.surface.Size = Vector3.new(thick, wide + 0.01, wide + 0.01)
	drink.surface.CFrame = bottom * CFrame.new(0, centre + up * (length / 2 - thick / 2 + 0.004), 0) * UPRIGHT
	floatIce(drink, bottom, centre + up * length / 2)
end

return DrinkModels
