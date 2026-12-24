-- Packs the Stop the Ball wheel into one model: src/shared/Models/BallWheel.rbxm.
--     lune run tools/models/ball-wheel        (from the repo root)
--
-- The model is the whole wheel and nothing else: it doesn't know which room it is in. It
-- stands on its pivot (bottom middle), so any map can use it: the game scales it to fit
-- the table and pivots it into place (src/client/Controllers/BallWheel.luau).

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Sizes = require("./ball-wheel-sizes")
local MeshIds = require("./ball-wheel-mesh-ids")

local Instance, CFrame, Vector3 = roblox.Instance, roblox.CFrame, roblox.Vector3
local Color3, Enum = roblox.Color3, roblox.Enum
local rgb = Color3.fromRGB

-- mesh = { colour, material, reflectance }
local LOOK = {
	Shell = { rgb(18, 16, 22), Enum.Material.SmoothPlastic, 0.12 },
	Track = { rgb(34, 24, 48), Enum.Material.SmoothPlastic, 0.08 },
	LaneOut = { rgb(74, 38, 122), Enum.Material.SmoothPlastic, 0.04 },
	LaneMid = { rgb(58, 29, 98), Enum.Material.SmoothPlastic, 0.04 },
	LaneIn = { rgb(74, 38, 122), Enum.Material.SmoothPlastic, 0.04 },
	Dish = { rgb(24, 20, 30), Enum.Material.SmoothPlastic, 0.1 },
	Stand = { rgb(46, 26, 74), Enum.Material.SmoothPlastic, 0.05 },
	Gold = { rgb(226, 176, 84), Enum.Material.Metal, 0.15 },
	BulbsA = { rgb(255, 214, 140), Enum.Material.Neon, 0 },
	BulbsB = { rgb(255, 214, 140), Enum.Material.Neon, 0 },
	TargetGlow = { rgb(255, 184, 52), Enum.Material.Neon, 0 },
	TargetLine = { rgb(255, 250, 232), Enum.Material.Neon, 0 },
}

local function base(part, name, parent)
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = parent
	return part
end

local wheel = Instance.new("Model")
wheel.Name = "BallWheel"
wheel:SetAttribute("HR_Radius", 7.86) -- to the outside of the foot, before scaling
-- An invisible part at the wheel's middle, so the model turns and scales about it.
local function middle(model)
	local root = base(Instance.new("Part"), "Root", model)
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = CFrame.new()
	root.Transparency = 1
	model.PrimaryPart = root
end
middle(wheel)

local target = Instance.new("Model")
target.Name = "Target"
target.Parent = wheel
middle(target)

local names = {}
for name in LOOK do
	table.insert(names, name)
end
table.sort(names)
for _, name in names do
	local look, info = LOOK[name], Sizes[name]
	local part = Instance.new("MeshPart")
	part.MeshId = `rbxassetid://{MeshIds[name]}`
	local size = Vector3.new(info.size[1], info.size[2], info.size[3])
	part.InitialSize = size
	part.Size = size
	-- Roblox's importer turns every mesh half a turn about its own middle; turn it back.
	part.CFrame = CFrame.new(info.centre[1], info.centre[2], info.centre[3]) * CFrame.Angles(0, math.pi, 0)
	part.RenderFidelity = Enum.RenderFidelity.Precise
	part.CollisionFidelity = Enum.CollisionFidelity.Box
	part.Color, part.Material, part.Reflectance = look[1], look[2], look[3]
	base(part, name, if string.sub(name, 1, 6) == "Target" then target else wheel)
	part.CastShadow = name == "Shell"
end

fs.writeDir("src/shared/Models")
fs.writeFile("src/shared/Models/BallWheel.rbxm", roblox.serializeModel({ wheel }))
print("wrote src/shared/Models/BallWheel.rbxm")
