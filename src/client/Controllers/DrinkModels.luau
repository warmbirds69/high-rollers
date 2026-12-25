--!strict
-- The chip shop's drinks as 3D models: the cup, mug or can comes from Shared/Models/Drinks (made by
-- tools/models/drinks), the liquid is added here so it can slosh and drain.
--
--   local drink = DrinkModels.build("drink_float", 1.4)
--   drink.model.Parent = workspace
--   DrinkModels.place(drink, cframe)     -- bottom middle of the drink, label facing -Z
--   DrinkModels.pour(drink, dt)          -- each frame: eases the level to drink.target
--
-- Everything is a soda or a slushie and looks it: a can, a slushie with a dome lid, a root beer
-- float with ice cream, a cherry and a SODA label (Roblox allows anything that looks like alcohol
-- only in 18+ games, so never a mug without its ice cream).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DrinkModels = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is X; this stands it up

-- Measurements of each drink before scaling (tools/models/drinks.luau).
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
	sealed: boolean?, -- no liquid to draw: a can, or slush that is in the model
	cream: number?, -- how thick the pale layer on top is
	bubbles: number, -- a second
}

local SPECS: { [string]: Spec } = {
	-- A clear cup of slush under a dome lid, with a straw. The slush is in the model, in layers.
	drink_slushie = {
		scale = 1.15,
		height = 2.8,
		lip = 0.42,
		straw = true,
		grip = Vector3.new(0.28, 0.85, 0.5),
		bottom = 0.04,
		length = 1.48,
		radius = 0.45,
		liquid = Color3.fromRGB(248, 34, 98),
		surface = Color3.fromRGB(255, 150, 185),
		sealed = true,
		bubbles = 0,
	},
	-- A mug of root beer with ice cream floating on it, a cherry and a straw.
	drink_float = {
		scale = 1.15,
		height = 2.8,
		lip = 0.44,
		straw = true,
		grip = Vector3.new(0.93, 1, 0),
		bottom = 0.245,
		length = 1.305,
		radius = 0.455,
		liquid = Color3.fromRGB(48, 17, 6),
		surface = Color3.fromRGB(200, 162, 100),
		cream = 0.22,
		bubbles = 6,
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
		bubbles = 0,
	},
}

type Level = { part: BasePart, y: number }
type Scoop = { part: BasePart, weld: Weld, at: CFrame }

export type Drink = {
	id: string,
	spec: Spec,
	scale: number,
	model: Model,
	root: BasePart,
	liquid: BasePart,
	surface: BasePart,
	fills: { Level }, -- layers of slush
	bits: { Level }, -- specks and lumps in it
	scoops: { Scoop }, -- floating on the soda
	level: number?, -- the fill these were last drawn for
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
	local fills: { Level }, bits: { Level }, scoops: { Scoop } = {}, {}, {}
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p ~= root then
			local weld = Instance.new("Weld")
			weld.Part0 = root
			weld.Part1 = p
			weld.C0 = root.CFrame:ToObjectSpace(p.CFrame)
			weld.Parent = p
			p.Anchored = false
			local at = weld.C0
			local kind = string.match(p.Name, "^(%a+)")
			if kind == "Fill" then
				table.insert(fills, { part = p, y = at.Y })
			elseif kind == "Bit" or kind == "BitPile" then
				table.insert(bits, { part = p, y = at.Y })
			elseif string.sub(p.Name, 1, 5) == "Scoop" then
				table.insert(scoops, { part = p, weld = weld, at = at })
			end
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
	local drink: Drink = {
		id = id,
		spec = spec,
		scale = size,
		model = model,
		root = root,
		liquid = liquid,
		surface = surface,
		fills = fills,
		bits = bits,
		scoops = scoops,
		level = nil,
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

-- Lets the level down to `fill` (0..1): slush above it is gone, showing the clear cup, and the ice
-- cream sinks with the soda until there is none left.
local function showLevel(drink: Drink, fill: number)
	local spec = drink.spec
	local level = (spec.bottom + spec.length * fill) * drink.scale
	for _, layer in drink.fills do
		layer.part.Transparency = if layer.y > level then 1 else 0
	end
	for _, bit in drink.bits do
		-- What is piled above the full cup goes with the first sip.
		local gone = fill < 0.99 and bit.y > level
		bit.part.Transparency = if gone or fill <= 0 then 1 else 0
	end
	local sunk = CFrame.new(0, -spec.length * (1 - fill) * drink.scale, 0)
	for _, scoop in drink.scoops do
		scoop.weld.C0 = sunk * scoop.at
		scoop.part.Transparency = if fill <= 0.02 then 1 else 0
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
	if drink.level ~= drink.fill then
		drink.level = drink.fill
		showLevel(drink, drink.fill)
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
		return
	end
	local wide = spec.radius * 2 * scale
	local centre = length / 2 + (full - length) * toMouth
	drink.liquid.Size = Vector3.new(length, wide, wide)
	drink.liquid.CFrame = bottom * CFrame.new(0, centre, 0) * UPRIGHT
	-- The lighter layer on top sits inside the cup, on whichever end of the liquid is higher.
	local thick = math.min((spec.cream or 0.05) * scale, length)
	local up = if bottom.UpVector.Y >= 0 then 1 else -1
	drink.surface.Size = Vector3.new(thick, wide + 0.01, wide + 0.01)
	drink.surface.CFrame = bottom * CFrame.new(0, centre + up * (length / 2 - thick / 2 + 0.004), 0) * UPRIGHT
end

return DrinkModels
