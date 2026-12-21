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
	Floor = Color3.fromRGB(40, 35, 38),
	Wall = Color3.fromRGB(38, 33, 36),
	WallPanel = Color3.fromRGB(52, 40, 38),
	Ceiling = Color3.fromRGB(14, 13, 16),
	Gold = Color3.fromRGB(212, 175, 55),
	GoldSoft = Color3.fromRGB(241, 210, 122),
	Felt = Color3.fromRGB(60, 38, 110), -- PurpleDeep
	FeltLine = Color3.fromRGB(123, 79, 224), -- Purple
	Leather = Color3.fromRGB(44, 34, 32),
	Carpet = Color3.fromRGB(48, 30, 66),
	Velvet = Color3.fromRGB(86, 42, 96),
	HostLeather = Color3.fromRGB(70, 52, 18),
	Warm = Color3.fromRGB(255, 214, 150),
}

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

-- A flat disc (cylinder lying on its side) of radius r, thickness h, top at y.
local function disc(name, r, h, topY, color, material, parent)
	return part({
		name = name,
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(h, r * 2, r * 2),
		cframe = CFrame.new(0, topY - h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = color,
		material = material,
		parent = parent,
	})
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

part({
	name = "Floor",
	size = Vector3.new(HALF_X * 2, 1, Z_MAX - Z_MIN),
	cframe = CFrame.new(0, FLOOR_Y - 0.5, (Z_MIN + Z_MAX) / 2),
	color = C.Floor,
	material = Enum.Material.Marble,
	parent = Structure,
})
part({
	name = "Ceiling",
	size = Vector3.new(HALF_X * 2, 1, Z_MAX - Z_MIN),
	cframe = CFrame.new(0, FLOOR_Y + HEIGHT + 0.5, (Z_MIN + Z_MAX) / 2),
	color = C.Ceiling,
	parent = Structure,
})

local walls = {
	{ "WallNorth", Vector3.new(HALF_X * 2, HEIGHT, 1), Vector3.new(0, 0, Z_MIN - 0.5), "x" },
	{ "WallSouth", Vector3.new(HALF_X * 2, HEIGHT, 1), Vector3.new(0, 0, Z_MAX + 0.5), "x" },
	{
		"WallWest",
		Vector3.new(1, HEIGHT, Z_MAX - Z_MIN),
		Vector3.new(-HALF_X - 0.5, 0, (Z_MIN + Z_MAX) / 2),
		"z",
	},
	{
		"WallEast",
		Vector3.new(1, HEIGHT, Z_MAX - Z_MIN),
		Vector3.new(HALF_X + 0.5, 0, (Z_MIN + Z_MAX) / 2),
		"z",
	},
}
for _, w in walls do
	local name, size, pos, along = w[1], w[2], w[3], w[4]
	local centre = Vector3.new(pos.X, FLOOR_Y + HEIGHT / 2, pos.Z)
	part({ name = name, size = size, cframe = CFrame.new(centre), color = C.Wall, parent = Structure })
	-- Inward offset for trim and panels.
	local inward = if along == "x"
		then Vector3.new(0, 0, if pos.Z < 0 then 0.6 else -0.6)
		else Vector3.new(if pos.X < 0 then 0.6 else -0.6, 0, 0)
	local length = if along == "x" then size.X else size.Z
	local function strip(stripName, y, h, color, material)
		local s = if along == "x" then Vector3.new(length, h, 0.2) else Vector3.new(0.2, h, length)
		part({
			name = stripName,
			size = s,
			cframe = CFrame.new(pos.X + inward.X, FLOOR_Y + y, pos.Z + inward.Z),
			color = color,
			material = material,
			castShadow = false,
			parent = Decor,
		})
	end
	strip(name .. "_Skirting", 0.6, 1.2, C.Leather, Enum.Material.SmoothPlastic)
	strip(name .. "_LowTrim", 1.3, 0.2, C.Gold, Enum.Material.Metal)
	strip(name .. "_Panel", 8, 11, C.WallPanel, Enum.Material.Wood)
	strip(name .. "_HighTrim", 14, 0.25, C.Gold, Enum.Material.Metal)
	strip(name .. "_Cornice", HEIGHT - 0.6, 0.5, C.Gold, Enum.Material.Metal)

	-- Gold wall sconces every 12 studs.
	local count = math.floor(length / 12)
	for i = 1, count do
		local t = (i - 0.5) / count * length - length / 2
		local p = if along == "x"
			then Vector3.new(t, FLOOR_Y + 11, pos.Z + inward.Z * 1.6)
			else Vector3.new(pos.X + inward.X * 1.6, FLOOR_Y + 11, (Z_MIN + Z_MAX) / 2 + t)
		local sconce = part({
			name = "Sconce",
			size = Vector3.new(0.8, 1.6, 0.8),
			cframe = CFrame.new(p),
			color = C.GoldSoft,
			material = Enum.Material.Neon,
			canCollide = false,
			castShadow = false,
			parent = Decor,
		})
		light(sconce, "PointLight", { Color = C.Warm, Brightness = 1.4, Range = 18, Shadows = false })
	end
end

---------------------------------------------------------------- carpet and inlay
disc("Carpet", 27, 0.1, FLOOR_Y + 0.1, C.Carpet, Enum.Material.Fabric, Structure)
disc("CarpetTrim", 27.4, 0.06, FLOOR_Y + 0.06, C.Gold, Enum.Material.Metal, Decor)
disc("TableRug", 15, 0.06, FLOOR_Y + 0.13, C.Floor, Enum.Material.Marble, Decor)
disc("TableRugTrim", 15.3, 0.04, FLOOR_Y + 0.12, C.Gold, Enum.Material.Metal, Decor)

---------------------------------------------------------------- the table
local TABLE_TOP = FLOOR_Y + 3.3
disc("Base", 2.4, 0.4, FLOOR_Y + 0.5, C.Gold, Enum.Material.Metal, TableModel)
part({
	name = "Pedestal",
	shape = Enum.PartType.Cylinder,
	size = Vector3.new(2.0, 2.2, 2.2),
	cframe = CFrame.new(0, FLOOR_Y + 1.5, 0) * CFrame.Angles(0, 0, math.rad(90)),
	color = C.Leather,
	parent = TableModel,
})
disc("Underside", 9.2, 0.5, TABLE_TOP - 0.7, C.Leather, Enum.Material.Wood, TableModel)
disc("GoldBand", 9.55, 0.2, TABLE_TOP - 0.55, C.Gold, Enum.Material.Metal, TableModel)
disc("Rail", 9.5, 0.7, TABLE_TOP, C.Leather, Enum.Material.Leather, TableModel)
disc("Felt", 8.2, 0.72, TABLE_TOP + 0.02, C.Felt, Enum.Material.Fabric, TableModel)
disc("FeltRing", 6.2, 0.73, TABLE_TOP + 0.03, C.FeltLine, Enum.Material.Fabric, TableModel)
disc("FeltCentre", 6.0, 0.74, TABLE_TOP + 0.04, C.Felt, Enum.Material.Fabric, TableModel)

---------------------------------------------------------------- seats
local function chair(parentFolder, name: string, seatPos: Vector3, facing: Vector3, opts)
	local look = lookAt(seatPos, Vector3.new(facing.X, seatPos.Y, facing.Z))
	local seat = part({
		class = "Seat",
		name = name,
		size = Vector3.new(2.6, 0.6, 2.4),
		cframe = look,
		color = opts.leather,
		material = Enum.Material.Leather,
		parent = parentFolder,
	})
	-- Players can't walk, so sitting only happens through the server.
	seat.Disabled = false
	local back = part({
		name = "Back",
		size = Vector3.new(2.6, opts.backHeight, 0.5),
		cframe = look * CFrame.new(0, opts.backHeight / 2 + 0.3, 1.2),
		color = opts.leather,
		material = Enum.Material.Leather,
		parent = seat,
	})
	part({
		name = "BackTrim",
		size = Vector3.new(2.7, 0.2, 0.6),
		cframe = look * CFrame.new(0, opts.backHeight + 0.4, 1.2),
		color = C.Gold,
		material = Enum.Material.Metal,
		castShadow = false,
		parent = seat,
	})
	part({
		name = "Leg",
		size = Vector3.new(0.6, seatPos.Y - FLOOR_Y - 0.3, 0.6),
		cframe = CFrame.new(seatPos.X, (seatPos.Y - 0.3 + FLOOR_Y) / 2, seatPos.Z),
		color = C.Gold,
		material = Enum.Material.Metal,
		parent = seat,
	})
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
		material = Enum.Material.Fabric,
		transparency = 0.55,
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
		material = Enum.Material.Fabric,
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
	material = Enum.Material.Wood,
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
	material = Enum.Material.Wood,
	parent = TableModel,
})
part({
	name = "ChipTrayTrim",
	size = Vector3.new(4.6, 0.12, 1.4),
	cframe = trayLook * CFrame.new(0, -0.12, 0),
	color = C.Gold,
	material = Enum.Material.Metal,
	parent = TableModel,
})

-- Audience: two tiers of 8 armchairs facing the table, behind the host seat.
local function riser(name, inner, outer, height)
	-- A ring segment approximated by boxes, wide enough for the chairs.
	for k = -4, 3 do
		local a0, a1 = k * 15 - 2, (k + 1) * 15 + 2
		local mid = (a0 + a1) / 2
		local r = (inner + outer) / 2
		local width = 2 * math.sin(math.rad((a1 - a0) / 2)) * outer
		local pos = around(mid, r, FLOOR_Y + height / 2)
		local look = lookAt(pos, Vector3.new(0, pos.Y, 0))
		part({
			name = name,
			size = Vector3.new(width, height, outer - inner),
			cframe = look,
			color = C.Leather,
			material = Enum.Material.Wood,
			parent = Structure,
		})
		part({
			name = name .. "Edge",
			size = Vector3.new(width, 0.12, 0.3),
			cframe = look * CFrame.new(0, height / 2 + 0.02, -(outer - inner) / 2 + 0.15),
			color = C.Gold,
			material = Enum.Material.Metal,
			castShadow = false,
			parent = Decor,
		})
	end
end
riser("RiserFront", 17, 21, 0.8)
riser("RiserBack", 21, 26, 2.2)

local spot = 0
for row, spec in { { radius = 19, y = FLOOR_Y + 0.8 + 1.8 }, { radius = 23.5, y = FLOOR_Y + 2.2 + 1.8 } } do
	for k = 0, 7 do
		spot += 1
		local angle = -52.5 + k * 15
		local seat = chair(AudienceSpots, `Spot_{spot}`, around(angle, spec.radius, spec.y), Vector3.zero, {
			leather = C.Velvet,
			backHeight = 2.8,
		})
		seat:SetAttribute("HR_Index", spot)
		seat:SetAttribute("HR_Row", row)
	end
end

---------------------------------------------------------------- chandelier and lights
local chandelierY = FLOOR_Y + HEIGHT - 6
local ring = part({
	name = "Chandelier",
	shape = Enum.PartType.Cylinder,
	size = Vector3.new(0.4, 9, 9),
	cframe = CFrame.new(0, chandelierY, 0) * CFrame.Angles(0, 0, math.rad(90)),
	color = C.Gold,
	material = Enum.Material.Metal,
	canCollide = false,
	parent = Decor,
})
part({
	name = "ChandelierGlow",
	shape = Enum.PartType.Cylinder,
	size = Vector3.new(0.5, 7.6, 7.6),
	cframe = CFrame.new(0, chandelierY - 0.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
	color = C.GoldSoft,
	material = Enum.Material.Neon,
	canCollide = false,
	castShadow = false,
	parent = Decor,
})
part({
	name = "ChandelierRod",
	size = Vector3.new(0.3, 5.8, 0.3),
	cframe = CFrame.new(0, chandelierY + 3.1, 0),
	color = C.Gold,
	material = Enum.Material.Metal,
	canCollide = false,
	parent = Decor,
})
light(ring, "SpotLight", {
	Color = C.Warm,
	Brightness = 6,
	Range = 40,
	Angle = 90,
	-- The disc is a cylinder turned on its side, so its local -X (Left) face points down.
	Face = Enum.NormalId.Left,
	Shadows = true,
})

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
light(fill, "PointLight", { Color = C.Warm, Brightness = 2.5, Range = 30, Shadows = false })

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
light(tableFill, "PointLight", { Color = C.Warm, Brightness = 2, Range = 24, Shadows = false })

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
