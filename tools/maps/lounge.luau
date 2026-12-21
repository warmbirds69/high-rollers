--!nonstrict
-- Builds assets/maps/Lounge.rbxm, the Lounge (the start place): a small black room
-- with one huge LED wall and no seats. Run from the repo root:  lune run tools/maps/lounge
--
-- The Lounge client relies on this structure:
--   Lounge (Model, attribute HR_EnvironmentId = "Lounge")
--     Screen          the LED wall; its front (-Z of the room, Front face) shows the
--                     leaderboard, ticker and live server list (LoungeScreen on the client)
--     Spawn           players arrive at the back, facing the screen
-- Positions: the room is centred at the origin, floor top at y = 0.2. The screen is on
-- the north wall (-Z) and faces +Z.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local FLOOR_Y = 0.2

-- Lune's CFrame.lookAt faces away from the target (opposite to Roblox), so build it by hand.
local function lookAt(pos, target)
	local look = (target - pos).Unit
	local right = look:Cross(Vector3.new(0, 1, 0)).Unit
	local up = right:Cross(look)
	return CFrame.fromMatrix(pos, right, up, -look)
end

local C = {
	Floor = Color3.fromRGB(12, 12, 14),
	Wall = Color3.fromRGB(10, 10, 12),
	Ceiling = Color3.fromRGB(6, 6, 8),
	Bezel = Color3.fromRGB(4, 4, 5),
	Screen = Color3.fromRGB(8, 8, 10),
	Gold = Color3.fromRGB(212, 175, 55),
	GoldSoft = Color3.fromRGB(241, 210, 122),
	Purple = Color3.fromRGB(123, 79, 224),
	Leather = Color3.fromRGB(18, 17, 19),
	Warm = Color3.fromRGB(255, 214, 150),
}

local root = Instance.new("Model")
root.Name = "Lounge"
root.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
root:SetAttribute("HR_EnvironmentId", "Lounge")

local function folder(name: string, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local Structure = folder("Structure", root)
local Decor = folder("Decor", root)

local function part(props)
	local p = Instance.new(props.class or "Part")
	p.Name = props.name or "Part"
	p.Anchored = true
	p.Size = props.size
	p.CFrame = props.cframe
	p.Color = props.color or C.Wall
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.reflectance then
		p.Reflectance = props.reflectance
	end
	if props.transparency then
		p.Transparency = props.transparency
	end
	if props.canCollide == false then
		p.CanCollide = false
	end
	if props.castShadow == false then
		p.CastShadow = false
	end
	p.Parent = props.parent
	return p
end

local function light(parent, class, props)
	local l = Instance.new(class)
	for k, v in props do
		l[k] = v
	end
	l.Parent = parent
	return l
end

---------------------------------------------------------------- room shell
local HALF_X, Z_MIN, Z_MAX, HEIGHT = 42, -32, 32, 32
local CENTER_Z = (Z_MIN + Z_MAX) / 2

part({
	name = "Floor",
	size = Vector3.new(HALF_X * 2, 1, Z_MAX - Z_MIN),
	cframe = CFrame.new(0, FLOOR_Y - 0.5, CENTER_Z),
	color = C.Floor,
	material = Enum.Material.Marble,
	reflectance = 0.12,
	parent = Structure,
})
part({
	name = "Ceiling",
	size = Vector3.new(HALF_X * 2, 1, Z_MAX - Z_MIN),
	cframe = CFrame.new(0, FLOOR_Y + HEIGHT + 0.5, CENTER_Z),
	color = C.Ceiling,
	parent = Structure,
})

local walls = {
	{ "WallNorth", Vector3.new(HALF_X * 2, HEIGHT, 1), Vector3.new(0, 0, Z_MIN - 0.5) },
	{ "WallSouth", Vector3.new(HALF_X * 2, HEIGHT, 1), Vector3.new(0, 0, Z_MAX + 0.5) },
	{ "WallWest", Vector3.new(1, HEIGHT, Z_MAX - Z_MIN), Vector3.new(-HALF_X - 0.5, 0, CENTER_Z) },
	{ "WallEast", Vector3.new(1, HEIGHT, Z_MAX - Z_MIN), Vector3.new(HALF_X + 0.5, 0, CENTER_Z) },
}
for _, w in walls do
	local name, size, pos = w[1], w[2], w[3]
	part({
		name = name,
		size = size,
		cframe = CFrame.new(pos.X, FLOOR_Y + HEIGHT / 2, pos.Z),
		color = C.Wall,
		material = Enum.Material.Slate,
		parent = Structure,
	})
end

-- Thin gold lines where the walls meet the floor and the ceiling.
local function trimRing(y: number, name: string, neon: boolean)
	local thickness = 0.18
	local inset = 0.05
	local runs = {
		{ Vector3.new(HALF_X * 2, thickness, thickness), Vector3.new(0, y, Z_MIN + inset) },
		{ Vector3.new(HALF_X * 2, thickness, thickness), Vector3.new(0, y, Z_MAX - inset) },
		{ Vector3.new(thickness, thickness, Z_MAX - Z_MIN), Vector3.new(-HALF_X + inset, y, CENTER_Z) },
		{ Vector3.new(thickness, thickness, Z_MAX - Z_MIN), Vector3.new(HALF_X - inset, y, CENTER_Z) },
	}
	for i, run in runs do
		part({
			name = `{name}_{i}`,
			size = run[1],
			cframe = CFrame.new(run[2]),
			color = if neon then C.GoldSoft else C.Gold,
			material = if neon then Enum.Material.Neon else Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = Decor,
		})
	end
end
trimRing(FLOOR_Y + 0.4, "FloorTrim", false)
trimRing(FLOOR_Y + HEIGHT - 0.4, "CeilingGlow", true)

-- Two thin gold vertical lines on each side wall, like panel seams.
for _, x in { -HALF_X + 0.05, HALF_X - 0.05 } do
	for _, z in { -12, 12 } do
		part({
			name = "Seam",
			size = Vector3.new(0.12, HEIGHT - 1, 0.12),
			cframe = CFrame.new(x, FLOOR_Y + HEIGHT / 2, z),
			color = C.Gold,
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = Decor,
		})
	end
end

---------------------------------------------------------------- the LED wall
local SCREEN_W, SCREEN_H = 64, 26
local SCREEN_Y = FLOOR_Y + 3 + SCREEN_H / 2
local SCREEN_Z = Z_MIN + 0.9

part({
	name = "Bezel",
	size = Vector3.new(SCREEN_W + 1.2, SCREEN_H + 1.2, 1),
	cframe = CFrame.new(0, SCREEN_Y, Z_MIN + 0.5),
	color = C.Bezel,
	material = Enum.Material.Metal,
	parent = Structure,
})
part({
	name = "BezelTrim",
	size = Vector3.new(SCREEN_W + 1.6, 0.15, 0.2),
	cframe = CFrame.new(0, SCREEN_Y - SCREEN_H / 2 - 0.7, Z_MIN + 1.05),
	color = C.Gold,
	material = Enum.Material.Metal,
	canCollide = false,
	castShadow = false,
	parent = Decor,
})

-- The screen faces +Z: its Front face (local -Z) has to point into the room, so turn it
-- half a circle. The client puts a SurfaceGui on Face = Front.
local screen = part({
	name = "Screen",
	size = Vector3.new(SCREEN_W, SCREEN_H, 0.4),
	cframe = CFrame.new(0, SCREEN_Y, SCREEN_Z) * CFrame.Angles(0, math.rad(180), 0),
	color = C.Screen,
	material = Enum.Material.SmoothPlastic,
	castShadow = false,
	parent = root,
})
screen:SetAttribute("HR_PixelsPerStud", 40)
-- The screen lights the room in a soft cool-white glow.
light(screen, "SurfaceLight", {
	Face = Enum.NormalId.Front,
	Color = Color3.fromRGB(190, 180, 230),
	Brightness = 2.5,
	Range = 40,
	Angle = 80,
	Shadows = false,
})

-- A low stage step under the screen.
part({
	name = "Stage",
	size = Vector3.new(SCREEN_W + 4, 0.8, 4),
	cframe = CFrame.new(0, FLOOR_Y + 0.4, Z_MIN + 2),
	color = C.Leather,
	material = Enum.Material.Marble,
	reflectance = 0.1,
	parent = Structure,
})
part({
	name = "StageEdge",
	size = Vector3.new(SCREEN_W + 4, 0.12, 0.2),
	cframe = CFrame.new(0, FLOOR_Y + 0.86, Z_MIN + 4),
	color = C.GoldSoft,
	material = Enum.Material.Neon,
	canCollide = false,
	castShadow = false,
	parent = Decor,
})

---------------------------------------------------------------- lights
-- Two warm downlights over the floor; the screen does most of the lighting.
for _, pos in { Vector3.new(-18, FLOOR_Y + HEIGHT - 1, 6), Vector3.new(18, FLOOR_Y + HEIGHT - 1, 6) } do
	local can = part({
		name = "Downlight",
		size = Vector3.new(1.6, 0.3, 1.6),
		cframe = CFrame.new(pos),
		color = C.GoldSoft,
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = Decor,
	})
	light(can, "SpotLight", {
		Color = C.Warm,
		Brightness = 2.2,
		Range = 40,
		Angle = 70,
		Face = Enum.NormalId.Bottom,
		Shadows = true,
	})
end

---------------------------------------------------------------- spawn
local spawn = part({
	class = "SpawnLocation",
	name = "Spawn",
	size = Vector3.new(6, 0.2, 6),
	cframe = lookAt(Vector3.new(0, FLOOR_Y + 0.1, Z_MAX - 5), Vector3.new(0, FLOOR_Y + 0.1, Z_MIN)),
	transparency = 1,
	castShadow = false,
	parent = root,
})
spawn.Duration = 0
spawn.Neutral = true
spawn.CanCollide = false

fs.writeDir("assets/maps")
fs.writeFile("assets/maps/Lounge.rbxm", roblox.serializeModel({ root }))
print("wrote assets/maps/Lounge.rbxm")
