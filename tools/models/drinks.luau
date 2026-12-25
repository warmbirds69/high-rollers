-- Packs the chip shop's drinks into one file: src/shared/Models/Drinks.rbxm.
--     lune run tools/models/drinks        (from the repo root)
--
-- A Folder with one Model per drink, named by its shop id. Each stands on its Root (bottom
-- middle, the label facing -Z). The game drains it (src/client/Controllers/DrinkModels.luau) by
-- the names of its parts:
--   Fill..   a layer of slush: goes when the level drops below it, showing the clear cup
--   Bit..    sits in or on the slush: goes when the level drops below it
--   Scoop..  floats on the soda and sinks with it
--
-- Every drink must be a soda or a slushie at a glance. The mug only works because of its ice cream
-- scoops, cherry, straw and SODA label: never a mug with just a foamy head, nor foil-topped
-- bottles, stemmed glasses or shot glasses. Roblox counts anything that looks like alcohol as
-- alcohol, which makes a game 18+.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Sizes = require("./drink-sizes")
local Ids = require("./drink-mesh-ids")

local Instance, CFrame, Vector3 = roblox.Instance, roblox.CFrame, roblox.Vector3
local Color3, Enum = roblox.Color3, roblox.Enum
local rgb = Color3.fromRGB

local PLASTIC, METAL = Enum.Material.SmoothPlastic, Enum.Material.Metal
-- { colour, material, transparency, reflectance }
local GOLD = { rgb(226, 176, 84), METAL, 0, 0.12 }
local PAPER = { rgb(222, 214, 205), PLASTIC, 0, 0 }
local ORANGE = { rgb(255, 122, 26), PLASTIC, 0, 0.06 }
local SILVER = { rgb(198, 202, 212), METAL, 0, 0.15 }
local RED = { rgb(226, 58, 62), PLASTIC, 0, 0 }
local WHITE = { rgb(206, 200, 194), PLASTIC, 0, 0 }
-- The lamp over the table is bright: pale colours have to start out fairly dark, or they burn out.
-- Not the Glass material: that hides see-through things behind it.
local FROSTED = { rgb(188, 204, 226), PLASTIC, 0.84, 0.06 }
local CLEAR = { rgb(188, 204, 226), PLASTIC, 0.8, 0.1 }
local SHELL = { rgb(188, 204, 226), PLASTIC, 0.87, 0.1 }
local RIM = { rgb(188, 204, 226), PLASTIC, 0.6, 0.1 }
local VANILLA = { rgb(230, 202, 150), PLASTIC, 0, 0 }
local CHERRY = { rgb(200, 16, 40), PLASTIC, 0, 0.12 }

local UPRIGHT = CFrame.Angles(0, 0, math.pi / 2) -- a Cylinder's axis is X

-- A mesh from drinks.glb, stretched about the drink's foot and then moved by `at`.
local function mesh(name: string, look, stretch, at)
	return { mesh = name, look = look, stretch = stretch or Vector3.one, at = at or CFrame.new() }
end
-- An upright cylinder of radius r from y0 to y1.
local function can(r: number, y0: number, y1: number, look)
	return {
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(y1 - y0, r * 2, r * 2),
		at = CFrame.new(0, (y0 + y1) / 2, 0) * UPRIGHT,
		look = look,
	}
end
local function box(size, at, look)
	return { shape = Enum.PartType.Block, size = size, at = CFrame.new(at), look = look }
end

local function ball(r: number, at, look)
	return { shape = Enum.PartType.Ball, size = Vector3.one * r * 2, at = CFrame.new(at), look = look }
end

-- A straight straw with slanted stripes, leaning towards whoever holds the drink (+Z). Its tip,
-- `to`, is where DrinkModels puts the lips. One full-length core with fatter bands round it: two
-- colours must never share a surface, or they flicker through each other.
local SLANT = math.rad(8)
local function straw(parts, from, to, r: number, core, bands)
	local along = to - from
	local frame = CFrame.new(from) * CFrame.Angles(math.atan2(along.Z, along.Y), 0, 0)
	parts.Straw = {
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(along.Magnitude, r * 2, r * 2),
		at = frame * CFrame.new(0, along.Magnitude / 2, 0) * UPRIGHT,
		look = core,
	}
	local count = math.floor(along.Magnitude / 0.17)
	for i = 1, count do
		parts[string.format("StrawBand%02d", i)] = {
			shape = Enum.PartType.Cylinder,
			size = Vector3.new(0.075, r * 2.1, r * 2.1),
			at = frame
				* CFrame.new(0, along.Magnitude * (i - 0.5) / count, 0)
				* CFrame.Angles(0, 0, SLANT)
				* UPRIGHT,
			look = bands[(i - 1) % #bands + 1],
		}
	end
end

-- A clear cup of slush, blue at the bottom and pink at the top, piled up under a dome lid.
local SLUSH = {
	{ 0, rgb(0, 158, 214) },
	{ 0.12, rgb(18, 120, 200) },
	{ 0.3, rgb(104, 48, 158) },
	{ 0.46, rgb(206, 28, 104) },
	{ 1, rgb(248, 34, 98) },
}
local function slushAt(p: number)
	for i = 2, #SLUSH do
		local low, high = SLUSH[i - 1], SLUSH[i]
		if p <= high[1] then
			return low[2]:Lerp(high[2], (p - low[1]) / (high[1] - low[1]))
		end
	end
	return SLUSH[#SLUSH][2]
end
local function slushie()
	local parts = {}
	local FOOT, RIM_Y, LAYERS = 0.04, 1.52, 24
	local function cup(y: number): number -- its radius at a height
		return 0.36 + 0.22 * y / RIM_Y
	end
	for i = 1, LAYERS do
		local y0 = FOOT + (RIM_Y - FOOT) * (i - 1) / LAYERS
		local y1 = FOOT + (RIM_Y - FOOT) * i / LAYERS
		local look = { slushAt((i - 0.5) / LAYERS), PLASTIC, 0, 0.03 }
		parts[string.format("Fill%02d", i)] = can(cup((y0 + y1) / 2), y0, y1, look)
	end
	-- The clear cup, inside the slush until it is drunk. Few pieces: their see-through ends add up.
	for i = 1, 5 do
		local y0 = FOOT + (RIM_Y - FOOT) * (i - 1) / 5
		parts[`Shell{i}`] = can(cup(y0) - 0.005, y0, FOOT + (RIM_Y - FOOT) * i / 5, SHELL)
	end
	parts.Foot = can(0.35, 0, FOOT + 0.01, RIM)
	-- Icy speckles all round, spread by the golden angle.
	for i = 1, 48 do
		local p = (i - 0.5) / 48
		local y, a = 0.1 + 1.32 * p, i * 2.39996
		local r = 0.026 + 0.018 * ((i * 7) % 5) / 4
		local out = cup(y) - r * 0.7
		local pale = slushAt(p):Lerp(rgb(255, 255, 255), 0.62)
		parts[string.format("Bit%02d", i)] =
			ball(r, Vector3.new(math.sin(a) * out, y, math.cos(a) * out), { pale, PLASTIC, 0, 0 })
	end
	-- The pile under the dome.
	for i, lump in
		{
			{ 0.3, Vector3.new(-0.16, 1.5, -0.12), 0 },
			{ 0.28, Vector3.new(0.2, 1.5, -0.08), 0.12 },
			{ 0.27, Vector3.new(0.02, 1.5, 0.2), 0.2 },
			{ 0.2, Vector3.new(0.02, 1.72, -0.08), 0.3 },
		}
	do
		parts[`BitPile{i}`] =
			ball(lump[1], lump[2], { slushAt(1):Lerp(rgb(255, 255, 255), lump[3]), PLASTIC, 0, 0.03 })
	end
	parts.LidRim = can(0.655, RIM_Y, RIM_Y + 0.05, RIM)
	parts.LidWall = can(0.6, RIM_Y - 0.08, RIM_Y + 0.1, RIM)
	parts.Dome = ball(0.56, Vector3.new(0, RIM_Y + 0.05, 0), CLEAR)
	straw(
		parts,
		Vector3.new(0, 0.6, 0),
		Vector3.new(0, 2.8, 0.42),
		0.068,
		{ rgb(220, 92, 40), PLASTIC, 0, 0 },
		{
			{ rgb(232, 158, 24), PLASTIC, 0, 0 },
			{ rgb(224, 136, 92), PLASTIC, 0, 0 },
		}
	)
	return parts
end

-- A frosted mug of root beer with vanilla ice cream, a cherry and a straw.
local MUG = Vector3.new(0.92, 1.14, 0.92)
local function float()
	local parts = {
		Glass = mesh("MugGlass", FROSTED, MUG),
		Label = mesh("MugLabel", PAPER, Vector3.new(0.8, 0.75, 0.92), CFrame.new(0, 0.5, -0.02)),
		ScoopLeft = ball(0.3, Vector3.new(-0.15, 1.72, -0.04), VANILLA),
		ScoopRight = ball(0.28, Vector3.new(0.17, 1.76, -0.08), VANILLA),
		ScoopTop = ball(0.29, Vector3.new(0, 2.02, -0.1), VANILLA),
		ScoopCherry = ball(0.095, Vector3.new(0, 2.36, -0.1), CHERRY),
	}
	local colors =
		{ rgb(255, 90, 150), rgb(70, 180, 255), rgb(255, 205, 60), rgb(130, 90, 230), rgb(90, 210, 130) }
	for i = 1, 10 do
		local a, up = i * 2.39996, 0.25 + 0.6 * ((i * 3) % 10) / 10
		local way =
			Vector3.new(math.sin(a) * math.sqrt(1 - up * up), up, math.cos(a) * math.sqrt(1 - up * up))
		parts[string.format("ScoopSprinkle%02d", i)] = {
			shape = Enum.PartType.Block,
			size = Vector3.new(0.09, 0.05, 0.05),
			at = CFrame.new(Vector3.new(0, 2.02, -0.1) + way * 0.285) * CFrame.Angles(a, a * 2, a * 3),
			look = { colors[i % #colors + 1], PLASTIC, 0, 0 },
		}
	end
	straw(parts, Vector3.new(0, 0.4, 0.1), Vector3.new(0, 2.8, 0.44), 0.055, WHITE, { RED })
	return parts
end

local DRINKS = {
	drink_slushie = slushie(),
	drink_float = float(),
	-- A little can of orange soda.
	drink_fizz = {
		Can = can(0.27, 0.07, 0.75, ORANGE),
		Foot = can(0.235, 0, 0.07, SILVER),
		Neck = can(0.245, 0.75, 0.79, SILVER),
		Top = can(0.225, 0.79, 0.81, SILVER),
		Opening = box(
			Vector3.new(0.1, 0.012, 0.13),
			Vector3.new(0, 0.81, 0.12),
			{ rgb(24, 20, 28), PLASTIC, 0, 0 }
		),
		Tab = box(Vector3.new(0.1, 0.02, 0.17), Vector3.new(0, 0.82, -0.05), SILVER),
		BandTop = can(0.273, 0.69, 0.71, GOLD),
		BandFoot = can(0.273, 0.11, 0.13, GOLD),
		Label = mesh("MugLabel", PAPER, Vector3.new(0.455, 0.6, 0.455), CFrame.new(0, -0.11, 0)),
	},
}

local function sorted(t)
	local names = {}
	for name in t do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

local function base(part, name, parent)
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.Parent = parent
end

local folder = Instance.new("Folder")
folder.Name = "Drinks"
for _, id in sorted(DRINKS) do
	local model = Instance.new("Model")
	model.Name = id
	local root = Instance.new("Part")
	root.Size = Vector3.new(0.1, 0.1, 0.1)
	root.CFrame = CFrame.new()
	root.Transparency = 1
	base(root, "Root", model)
	model.PrimaryPart = root
	for _, name in sorted(DRINKS[id]) do
		local piece = DRINKS[id][name]
		local look = piece.look
		local part
		if piece.mesh then
			local info = Sizes[piece.mesh]
			local size = Vector3.new(info.size[1], info.size[2], info.size[3])
			part = Instance.new("MeshPart")
			part.MeshId = `rbxassetid://{Ids[piece.mesh]}`
			part.InitialSize = size
			part.Size = size * piece.stretch
			-- Roblox's importer turns every mesh half a turn about its own middle; turn it back.
			part.CFrame = piece.at
				* CFrame.new(Vector3.new(info.centre[1], info.centre[2], info.centre[3]) * piece.stretch)
				* CFrame.Angles(0, math.pi, 0)
			part.RenderFidelity = Enum.RenderFidelity.Precise
			part.CollisionFidelity = Enum.CollisionFidelity.Box
		else
			part = Instance.new("Part")
			part.Shape = piece.shape
			part.Size = piece.size
			part.CFrame = piece.at
		end
		part.Color, part.Material, part.Transparency, part.Reflectance = look[1], look[2], look[3], look[4]
		if name == "Label" then
			part.TextureID = `rbxassetid://{Ids.LabelImage}`
		end
		base(part, name, model)
	end
	model.Parent = folder
end

fs.writeDir("src/shared/Models")
fs.writeFile("src/shared/Models/Drinks.rbxm", roblox.serializeModel({ folder }))
print("wrote src/shared/Models/Drinks.rbxm")
