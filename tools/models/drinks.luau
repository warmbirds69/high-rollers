-- Packs the chip shop's drinks into one file: src/shared/Models/Drinks.rbxm.
--     lune run tools/models/drinks        (from the repo root)
--
-- A Folder with one Model per drink, named by its shop id. Each stands on its Root (bottom
-- middle, the label facing -Z) and holds the glass only; the game adds the liquid
-- (src/client/Controllers/DrinkModels.luau).

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Sizes = require("./drink-sizes")
local Ids = require("./drink-mesh-ids")

local Instance, CFrame, Vector3 = roblox.Instance, roblox.CFrame, roblox.Vector3
local Color3, Enum = roblox.Color3, roblox.Enum
local rgb = Color3.fromRGB

local GOLD = { rgb(226, 176, 84), Enum.Material.Metal, 0, 0.12 }
local PAPER = { rgb(255, 255, 255), Enum.Material.SmoothPlastic, 0, 0 }
local CLEAR = { rgb(225, 232, 245), Enum.Material.Glass, 0.62, 0.05 }
-- Not the Glass material: that hides see-through things behind it, and this soda is clear.
local THIN = { rgb(232, 240, 250), Enum.Material.SmoothPlastic, 0.74, 0.08 }

-- drink = { part name = { mesh, { colour, material, transparency, reflectance } } }
local DRINKS = {
	drink_soda = {
		Glass = { "MugGlass", CLEAR },
		Gold = { "MugGold", GOLD },
		Foam = { "MugFoam", { rgb(250, 238, 212), Enum.Material.SmoothPlastic, 0, 0 } },
		Label = { "MugLabel", PAPER },
	},
	drink_grape = {
		Glass = { "BottleGlass", { rgb(104, 52, 158), Enum.Material.Glass, 0.3, 0.08 } },
		Gold = { "BottleGold", GOLD },
		Foil = { "BottleFoil", GOLD },
		Label = { "BottleLabel", PAPER },
	},
	drink_fizz = {
		Glass = { "FizzGlass", THIN },
		Gold = { "FizzGold", GOLD },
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
		local mesh, look = DRINKS[id][name][1], DRINKS[id][name][2]
		local info = Sizes[mesh]
		local part = Instance.new("MeshPart")
		local size = Vector3.new(info.size[1], info.size[2], info.size[3])
		part.MeshId = `rbxassetid://{Ids[mesh]}`
		part.InitialSize = size
		part.Size = size
		-- Roblox's importer turns every mesh half a turn about its own middle; turn it back.
		part.CFrame = CFrame.new(info.centre[1], info.centre[2], info.centre[3])
			* CFrame.Angles(0, math.pi, 0)
		part.RenderFidelity = Enum.RenderFidelity.Precise
		part.CollisionFidelity = Enum.CollisionFidelity.Box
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
