--!nonstrict
-- Builds assets/maps/GoldRoom.rbxm, the Gold Room environment, from code.
-- Run from the repo root:  lune run tools/maps/gold-room
--
-- The room server and client rely on this structure (checked at server start by RoomMap):
--   GoldRoom (Model, attribute HR_EnvironmentId = "GoldRoom")
--     TableSeats/Seat_1..9      Seat parts, attribute HR_Index, HR_Host (seat 5 only)
--     AudienceSpots/Spot_1..16  Seat parts, attribute HR_Index, HR_Row
--     Markers/RoomCamera        camera position and direction for the fixed room view
--     Markers/DealerSpot        where the dealer stands
--     Markers/CardArea_1..9     card area in front of each table seat
--     Markers/ChipTray          the dealer's chip tray (middle of its front lane)
--     Spawn                     hidden spawn; players are seated straight away
--   Parts with an HR_Detail attribute are hidden in Settings > "Potato mode".
--   Parts with an HR_Ambient attribute are brought to life by the client's RoomAmbience.
-- Look: a contemporary private lounge. Curved furniture comes from meshes that
-- tools/models/lounge.py makes; flat architecture is plain parts.
-- Positions: the table is centred at the origin, floor top at y = 0.2. The dealer stands on
-- the +Z side, facing the room camera on the -Z side, with the audience behind him.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Models = require("./lounge-models")
local MeshIds = require("./lounge-mesh-ids")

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
	Floor = Color3.fromRGB(64, 57, 66),
	Stone = Color3.fromRGB(58, 50, 60), -- dark veined marble: console, steps, fireplace
	StonePale = Color3.fromRGB(150, 136, 128), -- worktops
	Wall = Color3.fromRGB(38, 33, 42),
	Walnut = Color3.fromRGB(70, 51, 41),
	Ceiling = Color3.fromRGB(30, 27, 34),
	Brass = Color3.fromRGB(188, 150, 96),
	BrassDark = Color3.fromRGB(140, 108, 66),
	Glow = Color3.fromRGB(240, 172, 130),
	Globe = Color3.fromRGB(226, 162, 122), -- lamp globes, softer than the light strips
	Violet = Color3.fromRGB(140, 92, 255),
	Felt = Color3.fromRGB(62, 32, 132),
	FeltLine = Color3.fromRGB(190, 140, 76),
	Leather = Color3.fromRGB(46, 38, 52),
	LeatherSoft = Color3.fromRGB(66, 52, 78),
	HostLeather = Color3.fromRGB(118, 74, 40),
	HostSoft = Color3.fromRGB(146, 96, 54),
	Velvet = Color3.fromRGB(92, 48, 138),
	VelvetSoft = Color3.fromRGB(106, 60, 156),
	Cream = Color3.fromRGB(176, 158, 142),
	Rug = Color3.fromRGB(44, 32, 58),
	Leaf = Color3.fromRGB(38, 74, 46),
	Night = Color3.fromRGB(16, 13, 26),
	Warm = Color3.fromRGB(255, 228, 200),
	Lacquer = Color3.fromRGB(14, 12, 16),
}

local PLASTIC = Enum.Material.SmoothPlastic
local METAL = Enum.Material.Metal
local MARBLE = Enum.Material.Marble
local WOOD = Enum.Material.Wood
local LEATHER = Enum.Material.Leather
local CARPET = Enum.Material.Carpet
local GLASS = Enum.Material.Glass
local NEON = Enum.Material.Neon

local root = Instance.new("Model")
root.Name = "GoldRoom"
root.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
root:SetAttribute("HR_EnvironmentId", "GoldRoom")

local function folder(name: string, parent)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

local Structure = folder("Structure", root)
local Decor = folder("Decor", root)
local TableModel = folder("Table", root)
local TableSeats = folder("TableSeats", root)
local AudienceSpots = folder("AudienceSpots", root)
local Markers = folder("Markers", root)

local function part(props)
	local p = Instance.new(props.class or "Part")
	p.Name = props.name or "Part"
	p.Anchored = true
	p.Size = props.size
	p.CFrame = props.cframe
	p.Color = props.color or C.Wall
	p.Material = props.material or PLASTIC
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape then
		p.Shape = props.shape
	end
	if props.transparency then
		p.Transparency = props.transparency
	end
	if props.reflectance then
		p.Reflectance = props.reflectance
	end
	if props.canCollide == false then
		p.CanCollide = false
	end
	if props.noQuery then
		p.CanQuery = false
		p.CanTouch = false
	end
	if props.castShadow == false then
		p.CastShadow = false
	end
	p.Parent = props.parent
	return p
end

-- A decorative block: never touched, queried or collided with.
local function block(name: string, size, cframe, color, material, parent, shadow: boolean?)
	return part({
		name = name,
		size = size,
		cframe = cframe,
		color = color,
		material = material,
		canCollide = false,
		noQuery = true,
		castShadow = shadow == true,
		parent = parent,
	})
end

-- A decorative mesh from tools/models/lounge.py. cframe places the model's own origin.
type MeshOptions = { scale: number?, stretch: any, shadow: boolean?, transparency: number?, name: string? }
local function mesh(model: string, cframe, color, material, parent, options: MeshOptions?)
	local opts = options or {} :: MeshOptions
	local info = assert(Models[model], `no model {model}`)
	local id = assert(MeshIds[model], `no mesh id for {model}`)
	local full = Vector3.new(info.size[1], info.size[2], info.size[3])
	local scale = opts.stretch or Vector3.one * (opts.scale or 1)
	local p = Instance.new("MeshPart")
	p.Name = opts.name or model
	p.MeshId = `rbxassetid://{id}`
	p.InitialSize = full
	p.Size = full * scale
	-- Roblox's importer turns every mesh half a turn about its own middle; turn it back.
	p.CFrame = cframe
		* CFrame.new(Vector3.new(info.centre[1], info.centre[2], info.centre[3]) * scale)
		* CFrame.Angles(0, math.pi, 0)
	p.CollisionFidelity = Enum.CollisionFidelity.Box
	p.RenderFidelity = Enum.RenderFidelity.Precise -- the automatic versions lose the flutes and piping
	p.Color = color
	p.Material = material
	p.Transparency = opts.transparency or 0
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = opts.shadow == true
	p.Parent = parent
	return p
end

-- An upright cylinder of radius r and height h, its top at `top`.
local function drum(name, r, h, top, color, material, parent, solid: boolean?)
	local p = block(
		name,
		Vector3.new(h, r * 2, r * 2),
		CFrame.new(top.X, top.Y - h / 2, top.Z) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material,
		parent
	)
	p.Shape = Enum.PartType.Cylinder
	if solid then
		p.CanCollide = true
		p.CanQuery = true
	end
	return p
end

-- A wide disc of radius r and thickness h, its top at height `top`, centred on the table.
local function disc(name, r, h, top, color, material, parent)
	return mesh(
		"Disc",
		CFrame.new(0, top, 0),
		color,
		material,
		parent,
		{ stretch = Vector3.new(r / 10, h, r / 10), name = name }
	)
end

local function ball(name, r, at, color, material, parent)
	local p = block(name, Vector3.one * r * 2, CFrame.new(at), color, material, parent)
	p.Shape = Enum.PartType.Ball
	return p
end

local function marker(name, cframe, size, parent)
	return part({
		name = name,
		size = size or Vector3.new(1, 1, 1),
		cframe = cframe,
		transparency = 1,
		canCollide = false,
		noQuery = true,
		castShadow = false,
		parent = parent or Markers,
	})
end

local function make(class, props, parent)
	local l = Instance.new(class)
	for k, v in props do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- A light with no visible part.
local function lamp(name, class, at, props)
	local holder = marker(name, CFrame.new(at), Vector3.new(0.4, 0.4, 0.4), Decor)
	make(class, props, holder)
	return holder
end

-- Point on a circle around the table. Angle 0 is the dealer's side (+Z), 180 the camera's (-Z).
local function around(angleDeg: number, radius: number, y: number)
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a) * radius, y, math.cos(a) * radius)
end

local function yaw(degrees: number)
	return CFrame.Angles(0, math.rad(degrees), 0)
end

local FLOOR = CFrame.new(0, FLOOR_Y, 0)

---------------------------------------------------------------- room shell
local HALF_X, Z_MIN, Z_MAX, HEIGHT = 23, -21, 27, 18
local MID_Z, DEPTH = (Z_MIN + Z_MAX) / 2, Z_MAX - Z_MIN
local TOP = FLOOR_Y + HEIGHT

part({
	name = "Floor",
	size = Vector3.new(HALF_X * 2, 1, DEPTH),
	cframe = CFrame.new(0, FLOOR_Y - 0.5, MID_Z),
	color = C.Floor,
	material = MARBLE,
	reflectance = 0.08,
	castShadow = false,
	parent = Structure,
})
-- Fine brass lines between the floor's stone slabs.
for _, x in { -18, -9, 0, 9, 18 } do
	block(
		"FloorInlay",
		Vector3.new(0.1, 0.02, DEPTH),
		CFrame.new(x, FLOOR_Y + 0.01, MID_Z),
		C.BrassDark,
		METAL,
		Decor
	)
end
for _, z in { -17, -8 } do
	block(
		"FloorInlay",
		Vector3.new(HALF_X * 2, 0.02, 0.1),
		CFrame.new(0, FLOOR_Y + 0.012, z),
		C.BrassDark,
		METAL,
		Decor
	)
end
part({
	name = "Ceiling",
	size = Vector3.new(HALF_X * 2, 1, DEPTH),
	cframe = CFrame.new(0, TOP + 0.5, MID_Z),
	color = C.Ceiling,
	castShadow = false,
	parent = Structure,
})
mesh("CoveRing", CFrame.new(0, TOP, 0), C.Wall, PLASTIC, Decor)
mesh("CoveGlow", CFrame.new(0, TOP, 0), C.Violet, NEON, Decor):SetAttribute("HR_Ambient", "Breathe")
for _, at in
	{ { -16, -14 }, { 16, -14 }, { -16, 6 }, { 16, 6 }, { -9, 21 }, { 9, 21 }, { 0, -17 }, { 0, 21 } }
do
	drum("Downlight", 0.42, 0.06, Vector3.new(at[1], TOP + 0.01, at[2]), C.BrassDark, METAL, Decor)
	drum("DownlightGlow", 0.28, 0.06, Vector3.new(at[1], TOP - 0.02, at[2]), C.Glow, NEON, Decor)
end

-- Walls. Each has its own frame: X runs along it, -Z points into the room, y = 0 at the floor.
local function wallFrame(x, z, turn)
	return CFrame.new(x, FLOOR_Y, z) * yaw(turn)
end
local north = wallFrame(0, Z_MAX, 0)
local south = wallFrame(0, Z_MIN, 180)
local east = wallFrame(HALF_X, MID_Z, 90)
local west = wallFrame(-HALF_X, MID_Z, -90)

local function wall(name, frame, width)
	part({
		name = name,
		size = Vector3.new(width, HEIGHT, 1),
		cframe = frame * CFrame.new(0, HEIGHT / 2, 0.5),
		color = C.Wall,
		castShadow = false,
		parent = Structure,
	})
end
-- A piece on a wall: x along it, y up, `out` studs off its face, `depth` thick.
local function onWall(name, frame, x, y, w, h, out, depth, color, material)
	return block(
		name,
		Vector3.new(w, h, depth),
		frame * CFrame.new(x, y, -(out + depth / 2)),
		color,
		material,
		Decor
	)
end
-- Fluted walnut between y0 and y1, in as many equal boards as fit.
local function fluted(frame, x0, x1, y0, y1)
	local boards = math.max(1, math.round((x1 - x0) / 5))
	local width = (x1 - x0) / boards
	for i = 1, boards do
		mesh(
			"FlutedPanel",
			frame * CFrame.new(x0 + (i - 0.5) * width, (y0 + y1) / 2, 0),
			C.Walnut,
			WOOD,
			Decor,
			{ stretch = Vector3.new(width / 5, (y1 - y0) / 14, 1) }
		)
	end
end
-- Stone skirting, and a brass line with a hidden glow above the panels.
local function dress(frame, x0, x1)
	local mid, width = (x0 + x1) / 2, x1 - x0
	onWall("Skirting", frame, mid, 0.4, width, 0.8, 0, 0.4, C.Stone, MARBLE)
	onWall("PanelRail", frame, mid, 15.1, width, 0.14, 0, 0.42, C.Brass, METAL)
	onWall("WallCove", frame, mid, 15.4, width, 0.12, 0, 0.2, C.Glow, NEON)
end

wall("WallNorth", north, HALF_X * 2)
wall("WallSouth", south, HALF_X * 2)
wall("WallEast", east, DEPTH)

-- South: walnut from corner to corner, behind the room camera.
dress(south, -22.6, 22.98)
fluted(south, -22.6, 22.98, 0.8, 15)

-- East: walnut round a stone fireplace. Its frame runs along -Z, so x = MID_Z - z.
local FIRE_X = MID_Z - -4
dress(east, -DEPTH / 2 + 0.6, FIRE_X - 5)
dress(east, FIRE_X + 5, DEPTH / 2 - 0.45)
fluted(east, -DEPTH / 2 + 0.6, FIRE_X - 5, 0.8, 15)
fluted(east, FIRE_X + 5, DEPTH / 2 - 0.45, 0.8, 15)
onWall("Chimney", east, FIRE_X, 11.1, 10, 13.8, 0, 1, C.Stone, MARBLE)
onWall("HearthSide", east, FIRE_X - 4.4, 2.6, 1.2, 3.2, 0, 1, C.Stone, MARBLE)
onWall("HearthSide", east, FIRE_X + 4.4, 2.6, 1.2, 3.2, 0, 1, C.Stone, MARBLE)
onWall("HearthBase", east, FIRE_X, 0.5, 10, 1, 0, 1.6, C.Stone, MARBLE)
onWall("HearthBack", east, FIRE_X, 2.6, 7.6, 3.2, 0, 0.1, C.Lacquer, PLASTIC)
onWall("HearthTrim", east, FIRE_X, 4.3, 7.9, 0.14, 1, 0.08, C.Brass, METAL)
onWall("HearthTrim", east, FIRE_X, 1.09, 7.6, 0.14, 0.9, 0.1, C.Brass, METAL)
local embers = onWall("Embers", east, FIRE_X, 1.08, 6.8, 0.12, 0.3, 0.4, Color3.fromRGB(214, 74, 24), NEON)
embers:SetAttribute("HR_Ambient", "Fire")
-- Art above the fireplace: three brass rings, one inside the other's edge.
for i, ring in { { -1.1, 10.6, 0.42 }, { 1.2, 11.4, 0.3 }, { 0.5, 8.9, 0.2 } } do
	mesh(
		"HaloBody",
		east * CFrame.new(FIRE_X + ring[1], ring[2], -1 - i * 0.2) * CFrame.Angles(math.rad(90), 0, 0),
		C.Brass,
		METAL,
		Decor,
		{ scale = ring[3], name = "WallArt" }
	)
end

-- North: a stone slab with the house crown, between two lit display walls.
onWall("CrownSlab", north, 0, HEIGHT / 2, 13, HEIGHT, 0, 0.5, C.Stone, MARBLE)
for _, side in { -1, 1 } do
	onWall("SlabTrim", north, side * 6.58, HEIGHT / 2, 0.16, HEIGHT, 0, 0.6, C.Brass, METAL)
end
local crownFrame = north * CFrame.new(0, 11.4, -0.5)
for _, layer in { { 3.5, 0.1, 0, C.Glow, NEON }, { 3.3, 0.16, 0.1, C.Lacquer, PLASTIC } } do
	local plate = block(
		"CrownPlate",
		Vector3.new(layer[2], layer[1] * 2, layer[1] * 2),
		crownFrame * CFrame.new(0, 0, -(layer[3] + layer[2] / 2)) * yaw(90),
		layer[4],
		layer[5],
		Decor
	)
	plate.Shape = Enum.PartType.Cylinder
	if layer[5] == NEON then
		plate:SetAttribute("HR_Ambient", "Breathe")
	end
end
mesh("Crown", crownFrame * CFrame.new(0, 0, -0.3) * yaw(180), C.Brass, METAL, Decor, { scale = 0.78 })

-- What stands on the shelves: model, colour, material, scale. Nothing shaped like a bottle or
-- decanter, or the wall reads as a bar.
local display = {
	{ "VaseRound", C.Violet, PLASTIC, 0.95 },
	{ "Books", C.LeatherSoft, LEATHER, 1 },
	{ "Sculpture", C.Brass, METAL, 1.05 },
	{ "VaseRound", C.Cream, PLASTIC, 1.1 },
	{ "Books", C.Velvet, LEATHER, 1 },
	{ "Crown", C.Brass, METAL, 0.27 },
	{ "Sculpture", C.Violet, METAL, 0.95 },
	{ "Books", C.Walnut, LEATHER, 1 },
	{ "VaseRound", C.Velvet, GLASS, 1.05 },
}
for _, side in { -1, 1 } do
	local x0, x1 = 6.7, 22.4
	local mid, width = side * (x0 + x1) / 2, x1 - x0
	onWall("Skirting", north, mid, 0.4, width, 0.8, 0, 0.4, C.Stone, MARBLE)
	onWall("DisplayBase", north, mid, 3.4, width, 5.2, 0, 0.6, C.Walnut, WOOD)
	onWall("DisplayTop", north, mid, 16.4, width, 3.2, 0, 1.6, C.Walnut, WOOD)
	onWall("DisplayBack", north, mid, 10.4, width, 8.8, 0, 0.1, Color3.fromRGB(96, 70, 58), PLASTIC)
	for level = 0, 2 do
		local y = 6.1 + level * 2.95
		onWall("Shelf", north, mid, y, width, 0.2, 0.1, 1.5, C.StonePale, MARBLE)
		onWall("ShelfTrim", north, mid, y, width, 0.24, 1.6, 0.06, C.Brass, METAL)
		-- A light strip at the back of every shelf, washing up its back panel.
		onWall("ShelfGlow", north, mid, y + 0.17, width - 0.4, 0.14, 0.1, 0.14, C.Glow, NEON)
		for i, x in { 9, 12.4, 16.8, 20.2 } do
			local item = display[(i * 2 + level * 3 + (side + 1) * 2) % #display + 1]
			mesh(
				item[1],
				-- The crown is modelled about its middle, not its foot.
				north
					* CFrame.new(side * x, y + 0.1 + (if item[1] == "Crown" then 0.59 else 0), -0.95)
					* yaw(180 + (i * 37 + level * 20) % 40 - 20),
				item[2],
				item[3],
				Decor,
				{
					scale = item[4],
					name = "DisplayPiece",
					transparency = if item[3] == GLASS then 0.25 else 0,
				}
			)
		end
	end
	for i = 0, 2 do
		onWall("DisplayPost", north, side * (7.1 + i * 7.5), 10.4, 0.16, 8.8, 0.1, 1.56, C.BrassDark, METAL)
	end
	lamp("ShelfLight", "PointLight", Vector3.new(side * 14, FLOOR_Y + 11, Z_MAX - 4), {
		Color = C.Glow,
		Brightness = 0.7,
		Range = 15,
		Shadows = false,
	})
end

-- West: a wall of glass over the city.
local GLASS_TOP = 15.4
onWall("WindowSill", west, 0, 0.3, DEPTH, 0.6, -0.5, 1, C.Stone, MARBLE)
part({
	name = "WindowHeader",
	size = Vector3.new(DEPTH, HEIGHT - GLASS_TOP, 1),
	cframe = west * CFrame.new(0, (HEIGHT + GLASS_TOP) / 2, 0.5),
	color = C.Wall,
	castShadow = false,
	parent = Structure,
})
part({
	name = "WindowGlass",
	size = Vector3.new(DEPTH, GLASS_TOP - 0.6, 0.1),
	cframe = west * CFrame.new(0, (GLASS_TOP + 0.6) / 2, 0.3),
	color = Color3.fromRGB(120, 110, 160),
	transparency = 0.92,
	reflectance = 0.04,
	castShadow = false,
	noQuery = true,
	parent = Structure,
})
for i = 0, 6 do
	onWall(
		"Mullion",
		west,
		-DEPTH / 2 + 0.2 + i * (DEPTH - 0.4) / 6,
		(GLASS_TOP + 0.6) / 2,
		0.24,
		GLASS_TOP - 0.6,
		-0.2,
		0.5,
		C.BrassDark,
		METAL
	)
end
onWall("WindowRail", west, 0, GLASS_TOP + 0.07, DEPTH, 0.14, -0.1, 0.4, C.Brass, METAL)

-- The city, 34 to 120 studs out. The models stand along +X, so they are turned to -X.
local city = folder("City", Decor)
local cityFrame = CFrame.new(-HALF_X, FLOOR_Y, MID_Z) * yaw(180)
mesh("CityTowers", cityFrame, C.Night, PLASTIC, city)
mesh("CityWarm", cityFrame, Color3.fromRGB(176, 118, 88), NEON, city)
mesh("CityViolet", cityFrame, Color3.fromRGB(112, 72, 180), NEON, city)
mesh("CityCool", cityFrame, Color3.fromRGB(104, 122, 160), NEON, city)
local sky =
	block("NightSky", Vector3.new(1, 190, 420), CFrame.new(-HALF_X - 150, 25, MID_Z), C.Night, PLASTIC, city)
local gui = make("SurfaceGui", { Face = Enum.NormalId.Right, LightInfluence = 0, Brightness = 1 }, sky)
gui.CanvasSize = roblox.Vector2.new(64, 256)
local fade = make("Frame", {
	Size = roblox.UDim2.fromScale(1, 1),
	BorderSizePixel = 0,
	BackgroundColor3 = Color3.new(1, 1, 1),
}, gui)
make("UIGradient", {
	Rotation = 90,
	Color = roblox.ColorSequence.new({
		roblox.ColorSequenceKeypoint.new(0, Color3.fromRGB(9, 8, 22)),
		roblox.ColorSequenceKeypoint.new(0.32, Color3.fromRGB(28, 18, 58)),
		roblox.ColorSequenceKeypoint.new(0.5, Color3.fromRGB(92, 44, 104)),
		roblox.ColorSequenceKeypoint.new(0.62, Color3.fromRGB(176, 88, 84)),
		roblox.ColorSequenceKeypoint.new(1, Color3.fromRGB(40, 22, 50)),
	}),
}, fade)
-- Warning lights on the roofs; the client blinks them.
for _, at in { { 54, 22, -38 }, { 90, 40, 6 }, { 60, 18, 30 }, { 122, 50, -20 } } do
	local beacon = ball(
		"Beacon",
		0.4,
		(cityFrame * CFrame.new(at[1], at[2], at[3])).Position,
		Color3.fromRGB(255, 60, 60),
		NEON,
		city
	)
	beacon:SetAttribute("HR_Ambient", "Blink")
end

---------------------------------------------------------------- rug and steps
disc("RugEdge", 15.75, 0.06, FLOOR_Y + 0.06, C.BrassDark, METAL, Decor)
disc("Rug", 15.6, 0.12, FLOOR_Y + 0.12, C.Rug, CARPET, Structure)
disc("RugLine", 12.9, 0.02, FLOOR_Y + 0.14, C.BrassDark, METAL, Decor)
disc("RugCentre", 12.75, 0.02, FLOOR_Y + 0.155, C.Rug, CARPET, Decor)

for _, name in { "StepFront", "StepBack" } do
	mesh(name, FLOOR, C.Stone, MARBLE, Structure, { shadow = true })
	mesh(name .. "Brass", FLOOR, C.Brass, METAL, Decor)
	mesh(name .. "Glow", FLOOR, C.Violet, NEON, Decor):SetAttribute("HR_Ambient", "Breathe")
end

---------------------------------------------------------------- the table
local TABLE_TOP = FLOOR_Y + 3.3
local tableFrame = CFrame.new(0, TABLE_TOP, 0)
mesh("TableRail", tableFrame, C.Leather, LEATHER, TableModel, { shadow = true })
mesh("TableBrass", tableFrame, C.Brass, METAL, TableModel)
mesh("TableApron", tableFrame, C.Walnut, WOOD, TableModel)
mesh("TableDrum", tableFrame, C.StonePale, MARBLE, TableModel)
mesh("TableFoot", tableFrame, C.Brass, METAL, TableModel)
-- What rays hit: cards and chips look for the table under them.
drum("TableTop", 9.5, 0.5, Vector3.new(0, TABLE_TOP, 0), C.Leather, PLASTIC, TableModel, true)
disc("Felt", 8.25, 0.02, TABLE_TOP + 0.02, C.Felt, PLASTIC, TableModel)
disc("FeltRing", 5.88, 0.01, TABLE_TOP + 0.03, C.FeltLine, PLASTIC, TableModel)
disc("FeltCentre", 5.8, 0.01, TABLE_TOP + 0.04, C.Felt, PLASTIC, TableModel)

---------------------------------------------------------------- drinks
-- Soda cups with a lid and a straw. Never a bar glass: see tools/models/drinks.luau.
local GRAPE, ORANGE = Color3.fromRGB(126, 48, 160), Color3.fromRGB(240, 120, 36)
local function sodaCup(at, color)
	mesh(
		"Tumbler",
		CFrame.new(at),
		color,
		PLASTIC,
		Decor,
		{ stretch = Vector3.new(1, 1.3, 1), name = "Drink" }
	)
	drum("Drink", 0.26, 0.06, at + Vector3.new(0, 0.7, 0), Color3.fromRGB(240, 238, 244), PLASTIC, Decor)
	drum("Drink", 0.035, 0.3, at + Vector3.new(0.07, 1, 0), Color3.fromRGB(226, 58, 62), PLASTIC, Decor)
end
local function candle(at)
	drum("Candle", 0.2, 0.3, at + Vector3.new(0, 0.3, 0), C.Cream, PLASTIC, Decor)
	ball("CandleFlame", 0.09, at + Vector3.new(0, 0.42, 0), C.Glow, NEON, Decor):SetAttribute(
		"HR_Ambient",
		"Candle"
	)
end
local function sideTable(at)
	mesh("SideTable", CFrame.new(at + Vector3.new(0, 2.05, 0)), C.Brass, METAL, Decor)
	drum("SideTableTop", 0.95, 0.06, at + Vector3.new(0, 2.14, 0), C.StonePale, MARBLE, Decor)
	return at + Vector3.new(0, 2.14, 0)
end

---------------------------------------------------------------- seats
-- The Seat itself is hidden inside its cushion. Players can't walk, so only the server seats them.
local function seatPart(parent, name, at)
	local seat = part({
		class = "Seat",
		name = name,
		size = Vector3.new(2.6, 0.5, 2.4),
		cframe = lookAt(at, Vector3.new(0, at.Y, 0)),
		color = C.Leather,
		transparency = 1,
		castShadow = false,
		parent = parent,
	})
	seat.Disabled = false
	return seat
end

-- Table: 9 seats and the dealer, 36 degrees apart. Seat 5, opposite the dealer, is the host's.
-- SeatStyles keeps every part named "Leg" under a shop chair.
local SEAT_RADIUS = 11.6
for i = 1, 9 do
	local angle = 36 * i
	local isHost = i == 5
	local seat = seatPart(TableSeats, `Seat_{i}`, around(angle, SEAT_RADIUS, FLOOR_Y + 1.95))
	seat:SetAttribute("HR_Index", i)
	if isHost then
		seat:SetAttribute("HR_Host", true)
	end
	local kind = if isHost then "HostChair" else "Chair"
	local hide = if isHost then C.HostLeather else C.Leather
	local soft = if isHost then C.HostSoft else C.LeatherSoft
	mesh(kind .. "Shell", seat.CFrame, hide, LEATHER, seat, { shadow = true })
	mesh(kind .. "Pads", seat.CFrame, soft, LEATHER, seat)
	mesh(kind .. "Trim", seat.CFrame, C.Brass, METAL, seat)
	mesh("ChairCushion", seat.CFrame, soft, LEATHER, seat)
	mesh("ChairBase", seat.CFrame, C.Brass, METAL, seat, { name = "Leg" })

	-- Card area on the felt in front of the seat, framed by four strips.
	local cardPos = around(angle, 6.9, TABLE_TOP + 0.045)
	local cardLook = lookAt(cardPos, Vector3.new(0, cardPos.Y, 0))
	marker(`CardArea_{i}`, cardLook, Vector3.new(2.2, 0.05, 1.4))
	for _, side in { -1, 1 } do
		for _, strip in
			{
				{ Vector3.new(2.2, 0.02, 0.05), Vector3.new(0, 0, side * 0.675) },
				{ Vector3.new(0.05, 0.02, 1.3), Vector3.new(side * 1.075, 0, 0) },
			}
		do
			block("CardOutline", strip[1], cardLook * CFrame.new(strip[2]), C.FeltLine, PLASTIC, TableModel)
		end
	end
	-- A drink on the rail by most players' right hands.
	if i ~= 5 then
		local glass = around(angle - 12.5, 8.95, TABLE_TOP + 0.05)
		if i % 2 == 0 then
			sodaCup(glass, ORANGE)
		else
			sodaCup(glass, GRAPE)
		end
	end
end

-- Audience: two curved velvet sofas, one section to a spot.
local spot = 0
for row, spec in
	{
		{ radius = 19, y = FLOOR_Y + 0.6 + 1.78, turn = 0 },
		{ radius = 23.5, y = FLOOR_Y + 1.7 + 1.78, turn = 0 },
	}
do
	for k = 0, 7 do
		spot += 1
		local seat = seatPart(AudienceSpots, `Spot_{spot}`, around(-52.5 + k * 15, spec.radius, spec.y))
		seat:SetAttribute("HR_Index", spot)
		seat:SetAttribute("HR_Row", row)
		mesh(`Sofa{row}Seat`, seat.CFrame, C.Velvet, LEATHER, seat)
		mesh(`Sofa{row}Back`, seat.CFrame, C.VelvetSoft, LEATHER, seat, { shadow = true })
		mesh(`Sofa{row}Base`, seat.CFrame, C.Walnut, WOOD, seat, { name = "Leg" })
		mesh(`Sofa{row}Foot`, seat.CFrame, C.BrassDark, METAL, seat, { name = "Leg" })
	end
end

---------------------------------------------------------------- the dealer's side
local dealerPos = around(0, 10.6, FLOOR_Y)
marker("DealerSpot", lookAt(dealerPos, Vector3.new(0, FLOOR_Y, 0)), Vector3.new(2, 0.2, 2))
mesh("DealerDais", FLOOR * CFrame.new(0, 0.12, 0), C.Stone, MARBLE, TableModel)
mesh("DealerDaisGlow", FLOOR * CFrame.new(0, 0.12, 0), C.Glow, NEON, TableModel)
-- What the dealer's feet find.
part({
	name = "DealerFloor",
	size = Vector3.new(5, 0.3, 2.6),
	cframe = CFrame.new(0, FLOOR_Y + 0.12 + 0.17, 11.3),
	transparency = 1,
	castShadow = false,
	parent = TableModel,
})
mesh("ConsoleBody", FLOOR * CFrame.new(0, 0.12, 0), C.Walnut, WOOD, TableModel, { shadow = true })
mesh("ConsoleTop", FLOOR * CFrame.new(0, 0.12, 0), C.StonePale, MARBLE, TableModel)
mesh("ConsoleBrass", FLOOR * CFrame.new(0, 0.12, 0), C.Brass, METAL, TableModel)
mesh("ConsoleGlow", FLOOR * CFrame.new(0, 0.12, 0), C.Glow, NEON, TableModel):SetAttribute(
	"HR_Ambient",
	"Breathe"
)
local CONSOLE_Y = FLOOR_Y + 0.12 + 2.96
-- A pair of globe lamps frames him. They stand between two audience spots, so neither blocks
-- the camera when it cuts to someone on the sofas.
for _, side in { -1, 1 } do
	local foot = around(side * 15, 14.55, CONSOLE_Y)
	mesh("GlobeLamp", CFrame.new(foot), C.Brass, METAL, Decor)
	ball("Globe", 0.5, foot + Vector3.new(0, 1.36, 0), C.Globe, NEON, Decor)
	sodaCup(around(side * 30, 14.4, CONSOLE_Y), if side < 0 then GRAPE else ORANGE)
	mesh("VaseRound", CFrame.new(around(side * 34, 14.6, CONSOLE_Y)), C.Brass, METAL, Decor, { scale = 0.7 })
end
local trayPos = around(0, 7.45, TABLE_TOP + 0.2)
local trayLook = lookAt(trayPos, Vector3.new(0, trayPos.Y, 0))
marker("ChipTray", trayLook, Vector3.new(4.4, 0.3, 1.2))
-- Two curved lacquer trays, brass edged, filled with the players' own chip designs. The lane
-- between them stays clear for the House Prize and the deal.
local trayFrame = CFrame.new(0, TABLE_TOP + 0.03, 0)
mesh("TrayBody", trayFrame, C.Lacquer, PLASTIC, TableModel)
mesh("TrayBrass", trayFrame, C.Brass, METAL, TableModel)
mesh("TrayChipsPurple", trayFrame, Color3.fromRGB(92, 40, 178), PLASTIC, TableModel)
mesh("TrayChipsBlack", trayFrame, Color3.fromRGB(18, 18, 22), PLASTIC, TableModel)
mesh("TrayChipsGold", trayFrame, Color3.fromRGB(186, 134, 62), PLASTIC, TableModel)

---------------------------------------------------------------- round the table
-- Side tables tucked between the chairs, with drinks and candles.
for i, angle in { 54, 126, 234, 306 } do
	local top = sideTable(around(angle, 14.4, FLOOR_Y + 0.12))
	candle(top + Vector3.new(0.35, 0, 0.3))
	if i % 2 == 0 then
		sodaCup(top + Vector3.new(-0.4, 0, -0.1), GRAPE)
	else
		sodaCup(top + Vector3.new(-0.4, 0, -0.1), ORANGE)
	end
end

-- By the fire: two round armchairs, a low table and a tall lamp.
local function armchair(at, facing)
	local frame = lookAt(at, Vector3.new(facing.X, at.Y, facing.Z))
	mesh("ArmchairBody", frame, C.Cream, LEATHER, Decor, { shadow = true })
	mesh("ArmchairSeat", frame, C.Cream, LEATHER, Decor)
	mesh("ArmchairBase", frame, C.BrassDark, METAL, Decor)
end
armchair(Vector3.new(17.2, FLOOR_Y, -9.3), Vector3.new(20, 0, -4))
armchair(Vector3.new(17.4, FLOOR_Y, 1.2), Vector3.new(20, 0, -4))
local hearth = sideTable(Vector3.new(16.9, FLOOR_Y, -4.2))
candle(hearth + Vector3.new(0.3, 0, 0.3))
sodaCup(hearth + Vector3.new(-0.3, 0, 0.35), ORANGE)
sodaCup(hearth + Vector3.new(0, 0, -0.45), GRAPE)
local lampFrame = CFrame.new(20.6, FLOOR_Y, -12.6) * yaw(200)
mesh("ArcLamp", lampFrame, C.Brass, METAL, Decor)
ball("LampGlobe", 0.5, (lampFrame * CFrame.new(2.1, 4.95, 0)).Position, C.Globe, NEON, Decor)

-- By the window: a grand piano that plays itself.
local piano = CFrame.new(-18.6, FLOOR_Y, -3.4) * yaw(-8)
mesh("PianoBody", piano, C.Lacquer, PLASTIC, Decor, { shadow = true }).Reflectance = 0.12
mesh("PianoLid", piano, C.Lacquer, PLASTIC, Decor).Reflectance = 0.12
mesh("PianoBrass", piano, C.Brass, METAL, Decor)
mesh("PianoWhite", piano, Color3.fromRGB(226, 220, 210), PLASTIC, Decor)
mesh("PianoBlack", piano, C.Lacquer, PLASTIC, Decor)
mesh("PianoBench", piano * CFrame.new(0, 0, -4), C.Velvet, LEATHER, Decor)
for _, x in { -1, 1 } do
	block(
		"PianoBenchLeg",
		Vector3.new(0.16, 1.35, 0.9),
		piano * CFrame.new(x, 0.675, -4),
		C.Brass,
		METAL,
		Decor
	)
end

-- Tall plants soften the corners.
for i, at in
	{
		{ -19.8, -17.6, 1 },
		{ 19.5, -17.4, 1 },
		{ 19.2, 21.8, 1.12 },
		{ -19.2, 21.8, 1.12 },
		{ -20.2, 5.6, 0.85 },
	}
do
	local frame = CFrame.new(at[1], FLOOR_Y, at[2]) * yaw(i * 70)
	mesh("Planter", frame, if i % 2 == 0 then C.Lacquer else C.StonePale, PLASTIC, Decor, { scale = at[3] })
	local leaves = mesh("PlantLeaves", frame, C.Leaf, PLASTIC, Decor, { scale = at[3] })
	leaves.DoubleSided = true
	mesh("PlantStems", frame, Color3.fromRGB(66, 52, 38), PLASTIC, Decor, { scale = at[3] })
end

---------------------------------------------------------------- chandelier
-- Three rings of light and a cluster of glass rods; the client turns them very slowly.
local chandelier = folder("Chandelier", Decor)
for i, ring in { { 14.6, 1, 0 }, { 15.7, 0.7, 0 }, { 13.7, 0.5, 0 } } do
	local at = CFrame.new(0, FLOOR_Y + ring[1], 0)
		* CFrame.Angles(math.rad(i * 3 - 5), 0, math.rad(5 - i * 3))
	for _, piece in { "HaloBody", "HaloGlow" } do
		local glow = piece == "HaloGlow"
		mesh(
			piece,
			at,
			if glow then C.Glow else C.Brass,
			if glow then NEON else METAL,
			chandelier,
			{ scale = ring[2] }
		):SetAttribute("HR_Ambient", "Turn")
	end
end
local cluster = CFrame.new(0, FLOOR_Y + 16.4, 0)
mesh("CrystalRods", cluster, Color3.fromRGB(240, 226, 255), GLASS, chandelier, { transparency = 0.35 })
mesh("CrystalCaps", cluster, C.Brass, METAL, chandelier)
for _, at in { { 0, 0 }, { 3.3, 1.2 }, { -2.7, 2.2 }, { -0.6, -3.4 } } do
	block(
		"ChandelierCable",
		Vector3.new(0.05, 1.5, 0.05),
		CFrame.new(at[1], TOP - 0.75, at[2]),
		C.BrassDark,
		METAL,
		chandelier
	)
end

---------------------------------------------------------------- lights
-- One shadow light over the table; everything else is a soft pool.
lamp("TableKey", "SpotLight", Vector3.new(0, FLOOR_Y + 13, 0), {
	Color = C.Warm,
	Brightness = 2.4,
	Range = 34,
	Angle = 105,
	Face = Enum.NormalId.Bottom,
	Shadows = true,
}):SetAttribute("HR_Ambient", "Key")
lamp(
	"CrystalLight",
	"PointLight",
	Vector3.new(0, FLOOR_Y + 14.8, 0),
	{ Color = C.Warm, Brightness = 0.7, Range = 18, Shadows = false }
)
lamp(
	"ConsoleLight",
	"PointLight",
	Vector3.new(0, FLOOR_Y + 5.6, 13.2),
	{ Color = C.Glow, Brightness = 0.9, Range = 10, Shadows = false }
)
lamp(
	"CrownLight",
	"PointLight",
	Vector3.new(0, FLOOR_Y + 12, Z_MAX - 4),
	{ Color = C.Glow, Brightness = 0.9, Range = 14, Shadows = false }
)
lamp(
	"AudienceLight",
	"PointLight",
	Vector3.new(0, FLOOR_Y + 13, 15),
	{ Color = C.Warm, Brightness = 0.8, Range = 24, Shadows = false }
)
for _, z in { -10, 10 } do
	lamp(
		"CityLight",
		"PointLight",
		Vector3.new(-HALF_X + 4, FLOOR_Y + 8, z),
		{ Color = C.Violet, Brightness = 0.7, Range = 22, Shadows = false }
	)
end
lamp(
	"PianoLight",
	"SpotLight",
	Vector3.new(-17, FLOOR_Y + 15, -4),
	{ Color = C.Warm, Brightness = 1.6, Range = 20, Angle = 50, Face = Enum.NormalId.Bottom, Shadows = false }
)
lamp(
	"EastLight",
	"PointLight",
	Vector3.new(17, FLOOR_Y + 12, 6),
	{ Color = C.Warm, Brightness = 0.6, Range = 20, Shadows = false }
)
lamp(
	"SouthLight",
	"PointLight",
	Vector3.new(0, FLOOR_Y + 12, -16),
	{ Color = C.Warm, Brightness = 0.7, Range = 24, Shadows = false }
)
local fire = lamp("FireLight", "PointLight", Vector3.new(HALF_X - 2.6, FLOOR_Y + 2.6, -4), {
	Color = Color3.fromRGB(255, 142, 72),
	Brightness = 1.6,
	Range = 16,
	Shadows = false,
})
fire:SetAttribute("HR_Ambient", "Fire")

-- Flames, and dust drifting through the light over the table.
local flameBed =
	marker("Flames", CFrame.new(HALF_X - 0.5, FLOOR_Y + 1.2, -4), Vector3.new(0.3, 0.1, 6.4), Decor)
make("ParticleEmitter", {
	Texture = "rbxasset://textures/particles/fire_main.dds",
	Color = roblox.ColorSequence.new(Color3.fromRGB(255, 176, 96), Color3.fromRGB(255, 96, 40)),
	Size = roblox.NumberSequence.new({
		roblox.NumberSequenceKeypoint.new(0, 0.7),
		roblox.NumberSequenceKeypoint.new(0.4, 0.9),
		roblox.NumberSequenceKeypoint.new(1, 0.1),
	}),
	Transparency = roblox.NumberSequence.new({
		roblox.NumberSequenceKeypoint.new(0, 0.6),
		roblox.NumberSequenceKeypoint.new(0.3, 0.35),
		roblox.NumberSequenceKeypoint.new(1, 1),
	}),
	Lifetime = roblox.NumberRange.new(0.5, 0.9),
	Speed = roblox.NumberRange.new(1.2, 2.2),
	Rate = 34,
	LightEmission = 0.8,
	RotSpeed = roblox.NumberRange.new(-60, 60),
	Rotation = roblox.NumberRange.new(0, 360),
	SpreadAngle = roblox.Vector2.new(8, 8),
}, flameBed)
local air = marker("Dust", CFrame.new(0, FLOOR_Y + 8.5, 0), Vector3.new(18, 7, 18), Decor)
make("ParticleEmitter", {
	Texture = "rbxasset://textures/particles/sparkles_main.dds",
	Color = roblox.ColorSequence.new(C.Warm),
	Size = roblox.NumberSequence.new(0.06),
	Transparency = roblox.NumberSequence.new({
		roblox.NumberSequenceKeypoint.new(0, 1),
		roblox.NumberSequenceKeypoint.new(0.3, 0.55),
		roblox.NumberSequenceKeypoint.new(0.7, 0.55),
		roblox.NumberSequenceKeypoint.new(1, 1),
	}),
	Lifetime = roblox.NumberRange.new(7, 11),
	Speed = roblox.NumberRange.new(0.1, 0.35),
	Rate = 6,
	LightEmission = 1,
	SpreadAngle = roblox.Vector2.new(180, 180),
}, air)

---------------------------------------------------------------- camera and spawn
-- Fixed room view: across the table to the dealer, a little to one side so the host in the
-- nearest chair doesn't cover him.
marker("RoomCamera", lookAt(Vector3.new(4.5, FLOOR_Y + 12.6, -19.5), Vector3.new(-0.6, FLOOR_Y + 3.6, 3)))

local spawn = part({
	class = "SpawnLocation",
	name = "Spawn",
	size = Vector3.new(4, 0.2, 4),
	cframe = CFrame.new(-HALF_X + 4, FLOOR_Y + 0.1, Z_MIN + 7),
	transparency = 1,
	castShadow = false,
	parent = root,
})
spawn.Duration = 0
spawn.Neutral = true

---------------------------------------------------------------- potato mode
-- Small decorations that only cost speed: the client hides them in potato mode.
local DETAIL = {
	HaloBody = true, -- the glowing rings stay
	CrystalRods = true,
	CrystalCaps = true,
	Drink = true,
	DisplayPiece = true,
	PlantLeaves = true,
	PlantStems = true,
	Planter = true,
	VaseRound = true,
	WallArt = true,
	PianoBrass = true,
	PianoWhite = true,
	PianoBlack = true,
	CityCool = true,
	CityViolet = true,
	Candle = true,
	CandleFlame = true,
}
for _, item in Decor:GetDescendants() do
	if DETAIL[item.Name] then
		item:SetAttribute("HR_Detail", true)
	end
end

fs.writeDir("assets/maps")
fs.writeFile("assets/maps/GoldRoom.rbxm", roblox.serializeModel({ root }))
print(
	`wrote assets/maps/GoldRoom.rbxm ({#TableSeats:GetChildren()} table seats, {#AudienceSpots:GetChildren()} audience spots, {#root:GetDescendants()} instances)`
)
