-- Packs the chip shop's chairs and the VIP one into one file: src/shared/Models/Chairs.rbxm.
--     lune run tools/models/chairs        (from the repo root)
--
-- A Folder with one Model per chair, named by its shop id; "_short" is the version for seats
-- where a tall back would block the room's view. The origin is the seat's own centre. The
-- attribute HR_Top is how high the chair reaches above it (Controllers/SeatStyles picks by it).

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Sizes = require("./chair-sizes")
local Ids = require("./chair-mesh-ids")

local Instance, CFrame, Vector3 = roblox.Instance, roblox.CFrame, roblox.Vector3
local Color3, Enum = roblox.Color3, roblox.Enum
local rgb = Color3.fromRGB

local METAL, PLASTIC, LEATHER = Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Leather

-- { colour, material, reflectance }
local GOLD = { rgb(214, 164, 62), METAL, 0.12 }
local PALE = { rgb(255, 218, 122), METAL, 0.12 }
local VELVET = { rgb(100, 45, 150), PLASTIC, 0 }
local BLACK = { rgb(30, 27, 34), LEATHER, 0 }
local JEWEL = { rgb(140, 92, 255), Enum.Material.Neon, 0 }
local PEARL = { rgb(250, 244, 232), PLASTIC, 0.15 }
local GLOW = { rgb(240, 172, 130), Enum.Material.Neon, 0 } -- reads as warm gold in this room
local GOLD_LEATHER = { rgb(230, 184, 84), PLASTIC, 0.08 }
local DIAMOND = { rgb(205, 212, 235), Enum.Material.Neon, 0 }

local function throne(tag)
	return {
		[`Deco{tag}Gold`] = GOLD,
		[`Deco{tag}Pale`] = PALE,
		[`Deco{tag}Purple`] = VELVET,
		DecoSeat = VELVET,
		DecoBase = GOLD,
	}
end

local function royal(tag)
	return {
		[`Royal{tag}Gold`] = GOLD,
		[`Royal{tag}Pale`] = PALE,
		[`Royal{tag}Velvet`] = VELVET,
		[`Royal{tag}Jewels`] = JEWEL,
		[`Royal{tag}Pearls`] = PEARL,
		RoyalSeat = VELVET,
		RoyalBase = GOLD,
		RoyalStuds = JEWEL,
	}
end

local function winged(tag)
	return {
		[`Gold{tag}Wings`] = GOLD,
		[`Gold{tag}Plume`] = PALE,
		[`Gold{tag}Pale`] = PALE,
		[`Gold{tag}Soft`] = GOLD_LEATHER,
		[`Gold{tag}Gems`] = DIAMOND,
		GoldSeat = GOLD_LEATHER,
		GoldBase = GOLD,
		GoldGems = DIAMOND,
	}
end

local CHAIRS = {
	seat_velvet = { VelvetShell = VELVET, VelvetCushion = VELVET, VelvetGold = PALE },
	seat_vip = { VipShell = BLACK, VipTufts = BLACK, VipGold = PALE, VipGlow = GLOW },
	seat_goldthrone = throne("Tall"),
	seat_goldthrone_short = throne("Short"),
	seat_royal = royal("Tall"),
	seat_royal_short = royal("Short"),
	seat_vipgold = winged("Tall"),
	seat_vipgold_short = winged("Short"),
}

local function sorted(t)
	local names = {}
	for name in t do
		table.insert(names, name)
	end
	table.sort(names)
	return names
end

local folder = Instance.new("Folder")
folder.Name = "Chairs"
for _, id in sorted(CHAIRS) do
	local model = Instance.new("Model")
	model.Name = id
	local top = 0
	for _, name in sorted(CHAIRS[id]) do
		local look = CHAIRS[id][name]
		local info = Sizes[name]
		local size = Vector3.new(info.size[1], info.size[2], info.size[3])
		local part = Instance.new("MeshPart")
		part.Name = name
		part.MeshId = `rbxassetid://{assert(Ids[name], `no mesh id for {name}`)}`
		part.InitialSize = size
		part.Size = size
		-- Roblox's importer turns every mesh half a turn about its own middle; turn it back.
		part.CFrame = CFrame.new(info.centre[1], info.centre[2], info.centre[3])
			* CFrame.Angles(0, math.pi, 0)
		part.RenderFidelity = Enum.RenderFidelity.Precise
		part.CollisionFidelity = Enum.CollisionFidelity.Box
		part.Color, part.Material, part.Reflectance = look[1], look[2], look[3]
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.Parent = model
		top = math.max(top, info.centre[2] + info.size[2] / 2)
	end
	model:SetAttribute("HR_Top", top)
	model.Parent = folder
end

fs.writeDir("src/shared/Models")
fs.writeFile("src/shared/Models/Chairs.rbxm", roblox.serializeModel({ folder }))
print("wrote src/shared/Models/Chairs.rbxm")
