--!strict
-- The chip shop's drinks as 3D models: the glass comes from Shared/Models/Drinks (made by
-- tools/models/drinks), the liquid is added here so it can slosh and drain.
--
--   local drink = DrinkModels.build("drink_soda", 1.4)
--   drink.model.Parent = workspace
--   DrinkModels.place(drink, cframe)     -- bottom middle of the drink, label facing -Z
--   DrinkModels.pour(drink, dt)          -- each frame: eases the level to drink.target
--
-- Everything is soda or grape juice and says so on the glass (Roblox allows alcohol only in
-- 18+ experiences).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DrinkModels = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is X; this stands it up

-- Measurements of each drink before scaling (tools/models/drinks.py).
export type Spec = {
	scale: number, -- how big it is held and served
	height: number, -- of the opening
	lip: number, -- from the middle to the edge you drink from
	grip: Vector3, -- where the right hand goes
	bottom: number, -- the liquid: its lowest point, length and radius
	length: number,
	radius: number,
	liquid: Color3,
	surface: Color3,
	clear: number?, -- how see-through the liquid is (only in a glass that isn't Glass material)
	foam: number, -- thickness of the layer on top
	bubbles: number, -- a second
}

local SPECS: { [string]: Spec } = {
	drink_soda = {
		scale = 1.35,
		height = 1.69,
		lip = 0.56,
		grip = Vector3.new(1.0, 0.88, 0),
		bottom = 0.215,
		length = 1.39,
		radius = 0.495,
		liquid = Color3.fromRGB(110, 50, 20),
		surface = Color3.fromRGB(226, 210, 178),
		foam = 0.16,
		bubbles = 6,
	},
	drink_grape = {
		scale = 1.25,
		height = 2.72,
		lip = 0.1,
		grip = Vector3.new(0.16, 0.8, 0.5),
		bottom = 0.21,
		length = 1.12,
		radius = 0.415,
		liquid = Color3.fromRGB(116, 44, 178),
		surface = Color3.fromRGB(214, 180, 255),
		foam = 0.04,
		bubbles = 10,
	},
	drink_fizz = {
		scale = 1.15,
		height = 0.79,
		lip = 0.27,
		grip = Vector3.new(0.12, 0.42, 0.34),
		bottom = 0.19,
		length = 0.5,
		radius = 0.21,
		liquid = Color3.fromRGB(222, 238, 250),
		surface = Color3.fromRGB(246, 251, 255),
		clear = 0.6,
		foam = 0.04,
		bubbles = 22,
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
	foam: BasePart?, -- the full head on a fresh mug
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
	-- Opaque unless the spec says clear: Roblox doesn't draw see-through parts behind glass.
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
	local foam = model:FindFirstChild("Foam")
	local drink: Drink = {
		id = id,
		spec = spec,
		scale = size,
		model = model,
		root = root,
		liquid = liquid,
		surface = surface,
		foam = if foam and foam:IsA("BasePart") then foam else nil,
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
	local headOn = drink.fill > 0.93 and tilt < 40
	if drink.foam then
		drink.foam.Transparency = if headOn then 0 else 1
	end
	local empty = length < 0.03
	local clear = spec.clear or 0
	drink.liquid.Transparency = if empty then 1 else clear
	drink.surface.Transparency = if empty then 1 else clear * 0.6
	drink.bubbles.Enabled = not empty and tilt < 40
	if empty then
		-- Kept with the glass, so nothing is left behind.
		drink.liquid.CFrame = bottom
		drink.surface.CFrame = bottom
		return
	end
	local wide = spec.radius * 2 * scale
	local centre = length / 2 + (full - length) * toMouth
	drink.liquid.Size = Vector3.new(length, wide, wide)
	drink.liquid.CFrame = bottom * CFrame.new(0, centre, 0) * UPRIGHT
	-- The layer on top sits inside the glass, on whichever end of the liquid is higher.
	local thick = math.min(spec.foam * scale, length)
	local up = if bottom.UpVector.Y >= 0 then 1 else -1
	drink.surface.Size = Vector3.new(thick, wide + 0.01, wide + 0.01)
	drink.surface.CFrame = bottom * CFrame.new(0, centre + up * (length / 2 - thick / 2 + 0.004), 0) * UPRIGHT
end

return DrinkModels
