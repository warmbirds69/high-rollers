-- Packs the chip shop's drinks into one file: src/shared/Models/Drinks.rbxm.
--     lune run tools/models/drinks        (from the repo root)
--
-- A Folder with one Model per drink, named by its shop id. Each stands on its Root (bottom
-- middle, the label facing -Z) and holds the container only; the game adds the liquid
-- (src/client/Controllers/DrinkModels.luau).
--
-- Every drink must be soda or juice at a glance: a cup with a lid and straw, a juice box, a can.
-- No mugs with a foamy head, foil-topped bottles, stemmed glasses or shot glasses: Roblox counts
-- anything that looks like alcohol as alcohol, which makes a game 18+.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Sizes = require("./drink-sizes")
local Ids = require("./drink-mesh-ids")

local Instance, CFrame, Vector3 = roblox.Instance, roblox.CFrame, roblox.Vector3
local Color3, Enum = roblox.Color3, roblox.Enum
local rgb = Color3.fromRGB

local GOLD = { rgb(226, 176, 84), Enum.Material.Metal, 0, 0.12 }
local PAPER = { rgb(222, 214, 205), Enum.Material.SmoothPlastic, 0, 0 }
-- Not the Glass material: that hides see-through things behind it, and this soda is clear.
local THIN = { rgb(232, 240, 250), Enum.Material.SmoothPlastic, 0.74, 0.08 }

local PURPLE = { rgb(104, 52, 176), Enum.Material.SmoothPlastic, 0, 0.03 }
local LID = { rgb(244, 240, 248), Enum.Material.SmoothPlastic, 0, 0.03 }
local RED = { rgb(226, 58, 62), Enum.Material.SmoothPlastic, 0, 0 }
local WHITE = { rgb(246, 244, 240), Enum.Material.SmoothPlastic, 0, 0 }
local ORANGE = { rgb(255, 122, 26), Enum.Material.SmoothPlastic, 0, 0.06 }
local SILVER = { rgb(198, 202, 212), Enum.Material.Metal, 0, 0.15 }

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

-- A bendy striped straw: up from y0 at z, then leaning back towards whoever holds the drink
-- (+Z). Adds its pieces to `parts`; its tip is where DrinkModels puts the lips.
local STRAW = 0.055
local function straw(parts, y0: number, bend: number, z: number, reach: number)
	local function run(from, to, stripes: number, first: number)
		local step = (to - from) / stripes
		for i = 0, stripes - 1 do
			local middle = from + step * (i + 0.5)
			parts[`Straw{first + i}`] = {
				shape = Enum.PartType.Cylinder,
				-- A hair longer than its stripe, so the bend has no gap.
				size = Vector3.new(step.Magnitude + 0.02, STRAW * 2, STRAW * 2),
				at = CFrame.new(middle) * CFrame.Angles(math.atan2(step.Z, step.Y), 0, 0) * UPRIGHT,
				look = if (first + i) % 2 == 0 then RED else WHITE,
			}
		end
	end
	local corner = Vector3.new(0, bend, z)
	run(Vector3.new(0, y0, z), corner, 4, 1)
	run(corner, corner + Vector3.new(0, 0.6, 0.8) * reach, 3, 5)
end

local DRINKS = {
	-- A big see-through cup with a purple foot, a lid and a straw.
	drink_soda = {
		Glass = mesh("FizzGlass", THIN, Vector3.new(2, 2, 2)),
		Foot = can(0.5, 0, 0.46, PURPLE),
		FootBand = can(0.51, 0.42, 0.47, GOLD),
		Lid = can(0.61, 1.56, 1.68, LID),
		LidTop = can(0.5, 1.68, 1.77, LID),
		LidBand = can(0.615, 1.54, 1.58, GOLD),
		Label = mesh(
			"MugLabel",
			PAPER,
			Vector3.new(0.9, 0.9, 0.9),
			-- Leaning out a little, like the side of the cup.
			CFrame.new(0, 0.2, 0.07) * CFrame.Angles(math.rad(-4), 0, 0)
		),
	},
	-- A juice box with a straw.
	drink_grape = {
		Box = box(Vector3.new(1.04, 1.5, 0.7), Vector3.new(0, 0.75, 0), PURPLE),
		BandTop = box(Vector3.new(1.06, 0.09, 0.72), Vector3.new(0, 1.42, 0), GOLD),
		BandFoot = box(Vector3.new(1.06, 0.09, 0.72), Vector3.new(0, 0.08, 0), GOLD),
		Seam = box(Vector3.new(1.04, 0.09, 0.06), Vector3.new(0, 1.54, -0.12), PURPLE),
		-- The curved label pressed nearly flat (its middle ends up 0.03 in front of the box).
		Label = mesh("BottleLabel", PAPER, Vector3.new(1.16, 1.4, 0.1), CFrame.new(0, -0.17, -0.328)),
	},
	-- A little can of orange soda.
	drink_fizz = {
		Can = can(0.27, 0.07, 0.75, ORANGE),
		Foot = can(0.235, 0, 0.07, SILVER),
		Neck = can(0.245, 0.75, 0.79, SILVER),
		Top = can(0.225, 0.79, 0.81, SILVER),
		Opening = box(
			Vector3.new(0.1, 0.012, 0.13),
			Vector3.new(0, 0.81, 0.12),
			{ rgb(24, 20, 28), Enum.Material.SmoothPlastic, 0, 0 }
		),
		Tab = box(Vector3.new(0.1, 0.02, 0.17), Vector3.new(0, 0.82, -0.05), SILVER),
		BandTop = can(0.273, 0.69, 0.71, GOLD),
		BandFoot = can(0.273, 0.11, 0.13, GOLD),
		Label = mesh("MugLabel", PAPER, Vector3.new(0.455, 0.6, 0.455), CFrame.new(0, -0.11, 0)),
	},
}
straw(DRINKS.drink_soda, 0.5, 2.1, 0.08, 0.5)
straw(DRINKS.drink_grape, 1.4, 1.95, 0.1, 0.42)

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
