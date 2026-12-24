--!nonstrict
-- Builds assets/maps/GoldRoom.rbxm, the Gold Room environment, from code.
-- Run from the repo root:  lune run tools/maps/gold-room
--
-- The room server and client rely on this structure (checked at server start by RoomMap):
--   GoldRoom (Model, attribute HR_EnvironmentId = "GoldRoom")
--     TableSeats/Seat_1..9      Seat parts, attribute HR_Index, HR_Host (seat 5 only)
--     AudienceSpots/Spot_1..16  Seat parts, attribute HR_Index, HR_Row
--     Markers/RoomCamera        camera position and direction for the fixed room view
--     Markers/DealerSpot        where the dealer stands (Milestone 10)
--     Markers/CardArea_1..9     card area in front of each table seat
--     Markers/ChipTray          the dealer's chip tray
--     Spawn                     hidden spawn; players are seated straight away
-- Look: a clean room with chunky voxel pieces (wall bricks, stepped rings, table rail, tufted
-- chairs, lanterns, chandelier, crown). Flat areas that would only add parts stay as plain slabs:
-- voxel shapes are merged into rows (voxelDisc), so the whole room stays around 2,000 parts.
-- Positions: the table is centred at the origin, floor top at y = 0.2. The dealer side is -Z.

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
	Floor = Color3.fromRGB(38, 34, 44),
	FloorAlt = Color3.fromRGB(46, 41, 53),
	Wall = Color3.fromRGB(46, 39, 54),
	WallDark = Color3.fromRGB(26, 22, 32),
	Ceiling = Color3.fromRGB(20, 18, 24),
	Gold = Color3.fromRGB(206, 152, 74),
	GoldDark = Color3.fromRGB(120, 84, 44),
	Glow = Color3.fromRGB(255, 176, 120),
	Felt = Color3.fromRGB(54, 34, 104),
	FeltLine = Color3.fromRGB(116, 84, 190), -- Purple, lifted for the lit felt
	Leather = Color3.fromRGB(44, 37, 50),
	LeatherRaised = Color3.fromRGB(56, 47, 64),
	Carpet = Color3.fromRGB(60, 38, 84),
	Velvet = Color3.fromRGB(70, 42, 92),
	VelvetRaised = Color3.fromRGB(88, 56, 112),
	HostLeather = Color3.fromRGB(104, 74, 36),
	HostRaised = Color3.fromRGB(134, 98, 50),
	Warm = Color3.fromRGB(255, 222, 184),
	Violet = Color3.fromRGB(140, 92, 255),
}

local PLASTIC = Enum.Material.SmoothPlastic
-- Gold is plain plastic on purpose: Metal has nothing to reflect in a closed room and turns black.
local GILT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

-- Same map every time it is generated.
local seed = 7
local function random(): number
	seed = (seed * 16807) % 2147483647
	return seed / 2147483647
end

-- The colour a little lighter or darker, so neighbouring blocks read as separate blocks.
local function shade(color, amount: number)
	local k = 1 + (random() * 2 - 1) * amount
	return Color3.new(math.min(color.R * k, 1), math.min(color.G * k, 1), math.min(color.B * k, 1))
end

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
	p.Material = props.material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.shape then
		p.Shape = props.shape
	end
	if props.transparency then
		p.Transparency = props.transparency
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

-- A round shape made of square cells around the table, top at `topY`. colorAt(x, z, distance,
-- isEdge) returns a colour and a material, or nil for no cell. Neighbouring cells of one colour in
-- a row become a single part.
local function voxelDisc(name: string, cell: number, radius: number, topY: number, h: number, parent, colorAt)
	local n = math.ceil(radius / cell)
	local function inside(i: number, j: number): boolean
		return math.sqrt(i * i + j * j) * cell < radius
	end
	for j = -n, n do
		local startI, runColor, runMaterial = nil, nil, nil
		for i = -n, n + 1 do
			local color, material = nil, nil
			if inside(i, j) then
				local edge = not (
					inside(i - 1, j)
					and inside(i + 1, j)
					and inside(i, j - 1)
					and inside(i, j + 1)
				)
				color, material = colorAt(i * cell, j * cell, math.sqrt(i * i + j * j) * cell, edge)
			end
			if color ~= runColor or material ~= runMaterial then
				if runColor then
					local count = i - startI
					part({
						name = name,
						size = Vector3.new(count * cell, h, cell),
						cframe = CFrame.new((startI + (count - 1) / 2) * cell, topY - h / 2, j * cell),
						color = runColor,
						material = runMaterial,
						parent = parent,
					})
				end
				startI, runColor, runMaterial = i, color, material
			end
		end
	end
end

local function marker(name, cframe, size)
	return part({
		name = name,
		size = size or Vector3.new(1, 1, 1),
		cframe = cframe,
		transparency = 1,
		canCollide = false,
		noQuery = true,
		castShadow = false,
		parent = Markers,
	})
end

local function light(parent, class, props)
	local l = Instance.new(class)
	for k, v in props do
		l[k] = v
	end
	l.Parent = parent
	return l
end

-- Point on a circle around the table. Angle 0 faces the host side (+Z), 180 the dealer (-Z).
local function around(angleDeg: number, radius: number, y: number)
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a) * radius, y, math.cos(a) * radius)
end

---------------------------------------------------------------- room shell
local HALF_X, Z_MIN, Z_MAX, HEIGHT = 34, -30, 32, 26
local MID_Z = (Z_MIN + Z_MAX) / 2

part({
	name = "Floor",
	size = Vector3.new(HALF_X * 2, 1, Z_MAX - Z_MIN),
	cframe = CFrame.new(0, FLOOR_Y - 0.56, MID_Z),
	color = C.WallDark,
	parent = Structure,
})
part({
	name = "Ceiling",
	size = Vector3.new(HALF_X * 2, 1, Z_MAX - Z_MIN),
	cframe = CFrame.new(0, FLOOR_Y + HEIGHT + 0.5, MID_Z),
	color = C.Ceiling,
	parent = Structure,
})
-- Large polished tiles with a thin dark joint. Tiles fully under the carpet are left out.
local TILE = 4
for x = -HALF_X + TILE / 2, HALF_X - TILE / 2, TILE do
	for z = Z_MIN + 1, Z_MAX - 1, TILE do
		local depth = math.min(TILE, Z_MAX - z + TILE / 2)
		if math.sqrt(x * x + z * z) > 23 then
			local even = (math.floor(x / TILE) + math.floor(z / TILE)) % 2 == 0
			part({
				name = "Tile",
				size = Vector3.new(TILE - 0.08, 0.2, depth - 0.08),
				cframe = CFrame.new(x, FLOOR_Y - 0.1, math.min(z, Z_MAX - depth / 2)),
				color = if even then C.Floor else C.FloorAlt,
				castShadow = false,
				parent = Structure,
			})
		end
	end
end

-- Walls: a dark slab with voxel bricks in front, laid in a running bond, a few standing proud.
-- wallAt(t, y, out) is the point t along the wall, y up, `out` studs into the room.
local BRICK_W, BRICK_H = 4, 2
local BRICK_ROWS = 7 -- bricks up to the high trim at 14
local walls = {
	{
		name = "WallNorth",
		length = HALF_X * 2,
		size = Vector3.new(HALF_X * 2, HEIGHT, 1),
		turn = math.pi,
		origin = Vector3.new(0, 0, Z_MIN),
	},
	{
		name = "WallSouth",
		length = HALF_X * 2,
		size = Vector3.new(HALF_X * 2, HEIGHT, 1),
		turn = 0,
		origin = Vector3.new(0, 0, Z_MAX),
	},
	{
		name = "WallWest",
		length = Z_MAX - Z_MIN,
		size = Vector3.new(Z_MAX - Z_MIN, HEIGHT, 1),
		turn = -math.pi / 2,
		origin = Vector3.new(-HALF_X, 0, MID_Z),
	},
	{
		name = "WallEast",
		length = Z_MAX - Z_MIN,
		size = Vector3.new(Z_MAX - Z_MIN, HEIGHT, 1),
		turn = math.pi / 2,
		origin = Vector3.new(HALF_X, 0, MID_Z),
	},
}

-- A lantern like a voxel street lamp: dark gold caps and a glowing block, with its own warm light.
local function lantern(at)
	block("LanternTop", Vector3.new(1.3, 0.35, 1.3), at * CFrame.new(0, 0.85, 0), C.GoldDark, GILT, Decor)
	block("LanternTip", Vector3.new(0.7, 0.3, 0.7), at * CFrame.new(0, 1.15, 0), C.Gold, GILT, Decor)
	block("LanternBase", Vector3.new(1.3, 0.35, 1.3), at * CFrame.new(0, -0.85, 0), C.GoldDark, GILT, Decor)
	block("LanternFoot", Vector3.new(0.7, 0.5, 0.7), at * CFrame.new(0, -1.25, 0), C.Gold, GILT, Decor)
	block("LanternArm", Vector3.new(0.4, 0.4, 1), at * CFrame.new(0, -1.25, 0.6), C.Gold, GILT, Decor)
	local glow = block("Sconce", Vector3.new(0.9, 1.4, 0.9), at, C.Glow, NEON, Decor)
	light(glow, "PointLight", { Color = C.Warm, Brightness = 1, Range = 17, Shadows = false })
end

for _, w in walls do
	-- Wall frame: +Z points out of the room, X runs along the wall.
	local frame = CFrame.new(w.origin) * CFrame.Angles(0, w.turn, 0)
	local function wallAt(t: number, y: number, out: number)
		return frame * CFrame.new(t, FLOOR_Y + y, -out)
	end
	part({
		name = w.name,
		size = w.size,
		cframe = wallAt(0, HEIGHT / 2, -0.5),
		color = C.WallDark,
		parent = Structure,
	})
	local half = w.length / 2
	for row = 0, BRICK_ROWS - 1 do
		local left = -half - (if row % 2 == 1 then BRICK_W / 2 else 0)
		while left < half do
			local a, b = math.max(left, -half), math.min(left + BRICK_W, half)
			local proud = if random() < 0.16 then 0.42 else 0.25
			if b - a > 0.5 then
				block(
					w.name .. "Brick",
					Vector3.new(b - a - 0.1, BRICK_H - 0.1, proud),
					wallAt((a + b) / 2, row * BRICK_H + BRICK_H / 2, proud / 2),
					shade(C.Wall, 0.1),
					PLASTIC,
					Decor
				)
			end
			left += BRICK_W
		end
	end
	local function strip(name: string, y: number, h: number, depth: number, color, material)
		block(
			w.name .. name,
			Vector3.new(w.length, h, depth),
			wallAt(0, y, depth / 2),
			color,
			material,
			Decor
		)
	end
	strip("Skirting", 0.5, 1, 0.6, C.WallDark, PLASTIC)
	strip("LowTrim", 1.1, 0.2, 0.7, C.Gold, GILT)
	strip("HighTrim", 14.2, 0.4, 0.8, C.Gold, GILT)
	strip("Cove", 14.5, 0.12, 0.4, C.Violet, NEON)
	strip("Cornice", HEIGHT - 0.4, 0.8, 0.8, C.GoldDark, GILT)

	-- Pillars every ~12 studs with a lantern on each; the south wall leaves room for the crown.
	local count = math.floor(w.length / 12)
	for i = 0, count do
		local t = -half + i / count * w.length
		local corner = i == 0 or i == count
		local out = if corner then 0.9 else 1
		block("Pillar", Vector3.new(1.8, HEIGHT, 1.8), wallAt(t, HEIGHT / 2, out), C.Leather, PLASTIC, Decor)
		for _, cap in { { 0.7, 1.4 }, { 14.2, 1 }, { HEIGHT - 0.7, 1.4 } } do
			block("PillarCap", Vector3.new(2.5, cap[2], 2.5), wallAt(t, cap[1], out), C.Gold, GILT, Decor)
		end
		if not corner then
			lantern(wallAt(t, 9.6, 2.7))
		end
	end
end

-- The crown on the wall behind the host, facing the room camera.
local CROWN = {
	"#.....#.....#",
	"##...###...##",
	"###.#####.###",
	"#############",
	"##o###o###o##",
	".###########.",
	"#############",
}
for row, line in CROWN do
	for col = 1, #line do
		local ch = string.sub(line, col, col)
		if ch ~= "." then
			local gem = ch == "o"
			block(
				if gem then "CrownGem" else "Crown",
				Vector3.new(0.68, 0.68, if gem then 0.9 else 0.7),
				CFrame.new((7 - col) * 0.72, FLOOR_Y + 13.2 - row * 0.72, Z_MAX - 0.7),
				if gem then C.Violet else shade(C.Gold, 0.08),
				if gem then NEON else GILT,
				Decor
			)
		end
	end
end
local crownGlow = marker("CrownGlow", CFrame.new(0, FLOOR_Y + 10, Z_MAX - 4))
crownGlow.Parent = Decor
light(crownGlow, "PointLight", { Color = C.Warm, Brightness = 0.9, Range = 11, Shadows = false })

---------------------------------------------------------------- carpet and inlay
voxelDisc("Carpet", 2, 27, FLOOR_Y + 0.1, 0.4, Structure, function(_, _, d, edge)
	if edge then
		return C.Gold, GILT
	elseif d < 12 then
		return nil -- under the rug
	end
	return C.Carpet, PLASTIC
end)
voxelDisc("TableRug", 1, 15.4, FLOOR_Y + 0.16, 0.4, Structure, function(x, z, d, edge)
	if edge then
		return C.Gold, GILT
	elseif d < 1 then
		return C.Floor, PLASTIC
	end
	return (if (math.floor(x / 3) + math.floor(z / 3)) % 2 == 0 then C.Floor else C.FloorAlt), PLASTIC
end)

---------------------------------------------------------------- the table
local TABLE_TOP = FLOOR_Y + 3.3
local function solid(color, material)
	return function()
		return color, material
	end
end
voxelDisc("Base", 1, 5.2, FLOOR_Y + 0.5, 0.4, TableModel, solid(C.Gold, GILT))
voxelDisc("Pedestal", 1, 4.2, FLOOR_Y + 2.1, 1.6, TableModel, solid(C.Leather, PLASTIC))
voxelDisc("Underside", 1, 8.4, FLOOR_Y + 2.5, 0.5, TableModel, solid(C.WallDark, PLASTIC))
voxelDisc("GoldBand", 1, 9.6, FLOOR_Y + 2.75, 0.3, TableModel, solid(C.Gold, GILT))
-- The felt is flat (cards lie on it); only its ring is drawn in cells.
voxelDisc("Felt", 0.5, 8.6, TABLE_TOP + 0.02, 0.56, TableModel, function(_, _, d)
	return (if d >= 5.9 and d < 6.4 then C.FeltLine else C.Felt), PLASTIC
end)
-- Padded rail: one block per cell, so it reads as chunky leather blocks.
for x = -9, 9 do
	for z = -9, 9 do
		local d = math.sqrt(x * x + z * z)
		if d >= 8.2 and d < 9.6 then
			part({
				name = "Rail",
				size = Vector3.new(0.94, 0.72, 0.94),
				cframe = CFrame.new(x, TABLE_TOP - 0.22, z),
				color = shade(C.LeatherRaised, 0.08),
				parent = TableModel,
			})
		end
	end
end

---------------------------------------------------------------- seats
local function chair(parentFolder, name: string, seatPos: Vector3, facing: Vector3, opts)
	local look = lookAt(seatPos, Vector3.new(facing.X, seatPos.Y, facing.Z))
	local seat = part({
		class = "Seat",
		name = name,
		size = Vector3.new(2.6, 0.6, 2.4),
		cframe = look,
		color = opts.leather,
		parent = parentFolder,
	})
	-- Players can't walk, so sitting only happens through the server.
	seat.Disabled = false
	local h = opts.backHeight
	local back = part({
		name = "Back",
		size = Vector3.new(2.6, h, 0.5),
		cframe = look * CFrame.new(0, h / 2 + 0.3, 1.2),
		color = opts.leather,
		parent = seat,
	})
	-- Tufting: raised blocks on the front of the back.
	local rows = math.floor(h / 0.8)
	local pitch = h / rows
	for row = 1, rows do
		for col = -1, 1 do
			block(
				"Tuft",
				Vector3.new(0.76, pitch - 0.12, 0.2),
				look * CFrame.new(col * 0.85, 0.3 + (row - 0.5) * pitch, 0.88),
				opts.raised,
				PLASTIC,
				seat
			)
		end
	end
	block("BackTrim", Vector3.new(2.8, 0.25, 0.7), look * CFrame.new(0, h + 0.42, 1.2), C.Gold, GILT, seat)
	-- Gold corner blocks; the host chair gets a crown of three.
	for _, x in if opts.host then { -1.15, 0, 1.15 } else { -1.15, 1.15 } do
		local tall = if opts.host then (if x == 0 then 0.8 else 0.55) else 0.35
		block(
			"Finial",
			Vector3.new(0.45, tall, 0.5),
			look * CFrame.new(x, h + 0.54 + tall / 2, 1.2),
			C.Gold,
			GILT,
			seat
		)
	end
	for _, side in { -1, 1 } do
		block(
			"Arm",
			Vector3.new(0.34, 0.34, 1.5),
			look * CFrame.new(side * 1.45, 0.95, 0.5),
			opts.raised,
			PLASTIC,
			seat
		)
		block(
			"ArmPost",
			Vector3.new(0.28, 0.7, 0.28),
			look * CFrame.new(side * 1.45, 0.5, -0.05),
			C.Gold,
			GILT,
			seat
		)
	end
	block("SeatTrim", Vector3.new(2.7, 0.2, 2.5), look * CFrame.new(0, -0.36, 0), C.Gold, GILT, seat)
	local legHeight = seatPos.Y - FLOOR_Y - (opts.riser or 0) - 0.46
	for _, x in { -1, 1 } do
		for _, z in { -0.95, 0.95 } do
			block(
				"Leg",
				Vector3.new(0.38, legHeight, 0.38),
				look * CFrame.new(x, -0.46 - legHeight / 2, z),
				C.Gold,
				GILT,
				seat
			)
		end
	end
	back.CanTouch = false
	return seat
end

-- Table: 9 seats from 140 to -140 degrees, the dealer at 180. Seat 5 (the middle, facing
-- the dealer) is the host seat.
local SEAT_RADIUS = 11.6
local SEAT_Y = FLOOR_Y + 2
for i = 1, 9 do
	local angle = 140 - (i - 1) * 35
	local isHost = i == 5
	local seat = chair(TableSeats, `Seat_{i}`, around(angle, SEAT_RADIUS, SEAT_Y), Vector3.zero, {
		leather = if isHost then C.HostLeather else C.Leather,
		raised = if isHost then C.HostRaised else C.LeatherRaised,
		host = isHost,
		backHeight = if isHost then 4.2 else 3.2,
	})
	seat:SetAttribute("HR_Index", i)
	if isHost then
		seat:SetAttribute("HR_Host", true)
	end
	-- Card area on the felt in front of the seat.
	local cardPos = around(angle, 6.9, TABLE_TOP + 0.045)
	local cardLook = lookAt(cardPos, Vector3.new(0, cardPos.Y, 0))
	marker(`CardArea_{i}`, cardLook, Vector3.new(2.2, 0.05, 1.4))
	part({
		name = `CardOutline_{i}`,
		size = Vector3.new(2.2, 0.02, 1.4),
		cframe = cardLook,
		color = C.Gold,
		material = PLASTIC,
		transparency = 0.2,
		canCollide = false,
		noQuery = true,
		castShadow = false,
		parent = TableModel,
	})
	part({
		name = `CardInner_{i}`,
		size = Vector3.new(2.0, 0.025, 1.2),
		cframe = cardLook,
		color = C.Felt,
		material = PLASTIC,
		canCollide = false,
		noQuery = true,
		castShadow = false,
		parent = TableModel,
	})
end

-- Dealer spot and chip tray on the dealer side.
local dealerPos = around(180, 10.6, FLOOR_Y)
marker("DealerSpot", lookAt(dealerPos, Vector3.new(0, FLOOR_Y, 0)), Vector3.new(2, 0.2, 2))
part({
	name = "DealerStep",
	size = Vector3.new(4, 0.3, 3),
	cframe = lookAt(dealerPos + Vector3.new(0, 0.15, 0), Vector3.new(0, FLOOR_Y + 0.15, 0)),
	color = C.Leather,
	parent = TableModel,
})
local trayPos = around(180, 7.6, TABLE_TOP + 0.2)
local trayLook = lookAt(trayPos, Vector3.new(0, trayPos.Y, 0))
marker("ChipTray", trayLook, Vector3.new(4.4, 0.3, 1.2))
part({
	name = "ChipTray",
	size = Vector3.new(4.4, 0.3, 1.2),
	cframe = trayLook,
	color = C.Leather,
	parent = TableModel,
})
part({
	name = "ChipTrayTrim",
	size = Vector3.new(4.6, 0.12, 1.4),
	cframe = trayLook * CFrame.new(0, -0.12, 0),
	color = C.Gold,
	material = GILT,
	parent = TableModel,
})

-- Audience: two tiers of 8 armchairs facing the table, behind the host seat.
-- Stepped blocks with a thin gold nosing along the front. The top is flat, the front follows the voxel grid.
local function riser(name, inner, outer, height)
	voxelDisc(name, 1, outer, FLOOR_Y + height, height, Structure, function(x, z, d)
		if d < inner or math.abs(math.deg(math.atan2(x, z))) > 63 then
			return nil
		end
		return C.Leather, PLASTIC
	end)
	voxelDisc(name .. "Edge", 1, inner + 1, FLOOR_Y + height + 0.06, 0.18, Decor, function(x, z, d)
		if d < inner or math.abs(math.deg(math.atan2(x, z))) > 63 then
			return nil
		end
		return C.Gold, GILT
	end)
end
riser("RiserFront", 17, 21, 0.8)
riser("RiserBack", 21, 26.5, 2.2)

local spot = 0
for row, spec in
	{
		{ radius = 19, riser = 0.8, y = FLOOR_Y + 0.8 + 1.8 },
		{ radius = 23.5, riser = 2.2, y = FLOOR_Y + 2.2 + 1.8 },
	}
do
	for k = 0, 7 do
		spot += 1
		local angle = -52.5 + k * 15
		local seat = chair(AudienceSpots, `Spot_{spot}`, around(angle, spec.radius, spec.y), Vector3.zero, {
			leather = C.Velvet,
			raised = C.VelvetRaised,
			backHeight = 2.8,
			riser = spec.riser,
		})
		seat:SetAttribute("HR_Index", spot)
		seat:SetAttribute("HR_Row", row)
	end
end

---------------------------------------------------------------- chandelier and lights
local chandelierY = FLOOR_Y + HEIGHT - 6
-- Two stepped gold rings with glowing blocks hanging under them.
voxelDisc("Chandelier", 1, 5.6, chandelierY, 0.7, Decor, function(_, _, d)
	if d >= 4.4 then
		return C.Gold, GILT
	end
	return nil
end)
voxelDisc("ChandelierTop", 1, 2.6, chandelierY + 1.8, 0.7, Decor, function(_, _, d)
	if d >= 1.5 then
		return C.Gold, GILT
	end
	return nil
end)
for x = -5, 5 do
	for z = -5, 5 do
		local d = math.sqrt(x * x + z * z)
		if d >= 4.4 and d < 5.6 and (x + z) % 2 == 0 then
			block(
				"ChandelierGlow",
				Vector3.new(0.6, 1.1, 0.6),
				CFrame.new(x, chandelierY - 1.25, z),
				C.Glow,
				NEON,
				Decor
			)
			block(
				"ChandelierTip",
				Vector3.new(0.36, 0.3, 0.36),
				CFrame.new(x, chandelierY - 1.95, z),
				C.Gold,
				GILT,
				Decor
			)
		elseif d >= 1.5 and d < 2.6 and (x + z) % 2 == 0 then
			block(
				"ChandelierGlow",
				Vector3.new(0.6, 0.9, 0.6),
				CFrame.new(x, chandelierY + 0.65, z),
				C.Glow,
				NEON,
				Decor
			)
		end
	end
end
for _, turn in { 0, math.pi / 2 } do
	block(
		"ChandelierBar",
		Vector3.new(9, 0.4, 0.6),
		CFrame.new(0, chandelierY - 0.2, 0) * CFrame.Angles(0, turn, 0),
		C.GoldDark,
		GILT,
		Decor
	)
end
block("ChandelierRod", Vector3.new(0.6, 6, 0.6), CFrame.new(0, chandelierY + 3, 0), C.GoldDark, GILT, Decor)
-- The table's key light hangs below the chandelier, so its blocks don't shadow the table.
local key = marker("TableKey", CFrame.new(0, chandelierY - 2.4, 0))
key.Parent = Decor
light(key, "SpotLight", {
	Color = C.Warm,
	Brightness = 2.6,
	Range = 40,
	Angle = 100,
	Face = Enum.NormalId.Bottom,
	Shadows = true,
})
-- Purple accents from both sides, so dark leather and avatars separate from the walls.
for _, side in { -1, 1 } do
	local accent = marker("Accent", CFrame.new(side * 24, FLOOR_Y + 18, 4))
	accent.Parent = Decor
	light(accent, "PointLight", { Color = C.Violet, Brightness = 0.35, Range = 30, Shadows = false })
end

local fill = part({
	name = "AudienceFill",
	size = Vector3.new(1, 1, 1),
	cframe = CFrame.new(0, FLOOR_Y + HEIGHT - 2, 18),
	transparency = 1,
	canCollide = false,
	noQuery = true,
	castShadow = false,
	parent = Decor,
})
light(fill, "PointLight", { Color = C.Warm, Brightness = 1.7, Range = 30, Shadows = false })

-- Soft warm fill over the table so faces and cards read from the room camera.
local tableFill = part({
	name = "TableFill",
	size = Vector3.new(1, 1, 1),
	cframe = CFrame.new(0, FLOOR_Y + 12, -2),
	transparency = 1,
	canCollide = false,
	noQuery = true,
	castShadow = false,
	parent = Decor,
})
light(tableFill, "PointLight", { Color = C.Warm, Brightness = 0.6, Range = 24, Shadows = false })

---------------------------------------------------------------- camera and spawn
-- Fixed room view: above and behind the dealer, looking across the table to the audience.
marker("RoomCamera", lookAt(Vector3.new(0, FLOOR_Y + 17, -27), Vector3.new(0, FLOOR_Y + 3, 7)))

local spawn = part({
	class = "SpawnLocation",
	name = "Spawn",
	size = Vector3.new(4, 0.2, 4),
	cframe = CFrame.new(-HALF_X + 4, FLOOR_Y + 0.1, Z_MIN + 4),
	transparency = 1,
	castShadow = false,
	parent = root,
})
spawn.Duration = 0
spawn.Neutral = true

fs.writeDir("assets/maps")
fs.writeFile("assets/maps/GoldRoom.rbxm", roblox.serializeModel({ root }))
print(
	`wrote assets/maps/GoldRoom.rbxm ({#TableSeats:GetChildren()} table seats, {#AudienceSpots:GetChildren()} audience spots)`
)
