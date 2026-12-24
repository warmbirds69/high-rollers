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
-- Look: a modern luxury lounge in a stylized low-poly style: few, large, faceted pieces with
-- stepped edges, one shadow-casting light, and no pieces that cross each other. Round shapes are
-- cylinders or ring sectors (box + two wedges) that meet exactly at their edges.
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
	Floor = Color3.fromRGB(30, 27, 35),
	Wall = Color3.fromRGB(30, 26, 37),
	Panel = Color3.fromRGB(44, 36, 56),
	PanelFace = Color3.fromRGB(52, 42, 67),
	Ceiling = Color3.fromRGB(20, 18, 24),
	Gold = Color3.fromRGB(206, 152, 74),
	GoldDark = Color3.fromRGB(120, 84, 44),
	GoldTable = Color3.fromRGB(150, 106, 54), -- trim right under the table light
	GoldFoot = Color3.fromRGB(140, 100, 52), -- chair posts, so 25 of them stay quiet
	Glow = Color3.fromRGB(255, 176, 120),
	Felt = Color3.fromRGB(54, 34, 104),
	FeltLine = Color3.fromRGB(116, 84, 190), -- Purple, lifted for the lit felt
	Leather = Color3.fromRGB(44, 37, 50),
	LeatherRaised = Color3.fromRGB(56, 47, 64),
	Carpet = Color3.fromRGB(52, 34, 78),
	Rug = Color3.fromRGB(36, 31, 43),
	Velvet = Color3.fromRGB(78, 46, 108),
	VelvetRaised = Color3.fromRGB(92, 56, 124),
	HostLeather = Color3.fromRGB(104, 74, 36),
	HostRaised = Color3.fromRGB(134, 98, 50),
	Warm = Color3.fromRGB(255, 222, 184),
	Violet = Color3.fromRGB(140, 92, 255),
}

local PLASTIC = Enum.Material.SmoothPlastic
-- Gold is plain plastic on purpose: Metal has nothing to reflect in a closed room and turns black.
local GILT = Enum.Material.SmoothPlastic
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

-- A flat disc (cylinder lying on its side) of radius r, thickness h, top at y.
local function disc(name, r, h, topY, color, material, parent, shadow: boolean?)
	return part({
		name = name,
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(h, r * 2, r * 2),
		cframe = CFrame.new(0, topY - h / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color = color,
		material = material,
		castShadow = shadow == true,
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

-- One straight facet of a ring around the table, from angle a0 to a1 (degrees) and radius r0 to
-- r1: a box plus a wedge on each side, so neighbouring facets meet without crossing.
local function sector(name, a0, a1, r0, r1, topY, h, color, material, parent, shadow: boolean?)
	local half = math.rad((a1 - a0) / 2)
	local inner, outer = r0 * math.cos(half), r1 * math.cos(half)
	local depth = outer - inner
	local width = 2 * r0 * math.sin(half)
	local side = (2 * r1 * math.sin(half) - width) / 2
	-- Frame: +Z points away from the table.
	local frame = CFrame.Angles(0, math.rad((a0 + a1) / 2), 0)
		* CFrame.new(0, topY - h / 2, (inner + outer) / 2)
	part({
		name = name,
		size = Vector3.new(width, h, depth),
		cframe = frame,
		color = color,
		material = material,
		castShadow = shadow == true,
		parent = parent,
	})
	for _, s in { -1, 1 } do
		part({
			class = "WedgePart",
			name = name,
			size = Vector3.new(h, side, depth),
			cframe = frame * CFrame.fromMatrix(
				Vector3.new(s * (width + side) / 2, 0, 0),
				Vector3.new(0, -s, 0),
				Vector3.new(s, 0, 0),
				Vector3.new(0, 0, 1)
			),
			color = color,
			material = material,
			castShadow = shadow == true,
			parent = parent,
		})
	end
end

---------------------------------------------------------------- room shell
local HALF_X, Z_MIN, Z_MAX, HEIGHT = 34, -30, 32, 26
local MID_Z = (Z_MIN + Z_MAX) / 2

part({
	name = "Floor",
	size = Vector3.new(HALF_X * 2, 1, Z_MAX - Z_MIN),
	cframe = CFrame.new(0, FLOOR_Y - 0.5, MID_Z),
	color = C.Floor,
	castShadow = false,
	parent = Structure,
}).Reflectance =
	0.06
part({
	name = "Ceiling",
	size = Vector3.new(HALF_X * 2, 1, Z_MAX - Z_MIN),
	cframe = CFrame.new(0, FLOOR_Y + HEIGHT + 0.5, MID_Z),
	color = C.Ceiling,
	castShadow = false,
	parent = Structure,
})
-- A round ceiling tray with a violet glow round its edge.
disc("CeilingGlow", 15, 0.3, FLOOR_Y + HEIGHT, C.Violet, NEON, Decor)
disc("CeilingTray", 14.5, 0.6, FLOOR_Y + HEIGHT - 0.3, C.Panel, PLASTIC, Decor)
disc("CeilingTrayInner", 11, 0.4, FLOOR_Y + HEIGHT - 0.9, C.Ceiling, PLASTIC, Decor)

-- Walls: a dark slab with wide two-step panels. Between them stand gold fins and, every other
-- gap, a tall warm light strip. The corners stay clear, so nothing from two walls meets there.
local walls = {
	{
		name = "WallNorth",
		length = HALF_X * 2,
		turn = math.pi,
		origin = Vector3.new(0, 0, Z_MIN),
		panels = 6,
	},
	{ name = "WallSouth", length = HALF_X * 2, turn = 0, origin = Vector3.new(0, 0, Z_MAX), panels = 5 },
	{
		name = "WallWest",
		length = Z_MAX - Z_MIN,
		turn = -math.pi / 2,
		origin = Vector3.new(-HALF_X, 0, MID_Z),
		panels = 5,
	},
	{
		name = "WallEast",
		length = Z_MAX - Z_MIN,
		turn = math.pi / 2,
		origin = Vector3.new(HALF_X, 0, MID_Z),
		panels = 5,
	},
}
for _, w in walls do
	-- Wall frame: +Z points out of the room, X runs along the wall.
	local frame = CFrame.new(w.origin) * CFrame.Angles(0, w.turn, 0)
	-- A piece `out` studs off the wall face, `depth` thick.
	local function piece(
		name: string,
		t: number,
		y: number,
		width: number,
		h: number,
		out: number,
		depth: number,
		color,
		material
	)
		return block(
			name,
			Vector3.new(width, h, depth),
			frame * CFrame.new(t, FLOOR_Y + y, -(out + depth / 2)),
			color,
			material,
			Decor
		)
	end
	part({
		name = w.name,
		size = Vector3.new(w.length, HEIGHT, 1),
		cframe = frame * CFrame.new(0, HEIGHT / 2, 0.5) + Vector3.new(0, FLOOR_Y, 0),
		color = C.Wall,
		castShadow = false,
		parent = Structure,
	})
	local span = w.length - 3 -- clear of the corners
	piece("Skirting", 0, 0.7, span, 1.4, 0, 0.8, C.Leather, PLASTIC)
	piece("SkirtingGold", 0, 1.5, span, 0.2, 0, 0.6, C.Gold, GILT)
	piece("TopGold", 0, 18.1, span, 0.2, 0, 0.6, C.Gold, GILT)
	piece("Cove", 0, 18.4, span, 0.2, 0, 0.3, C.Violet, NEON)
	local pitch = span / w.panels
	for i = 1, w.panels do
		local t = -span / 2 + (i - 0.5) * pitch
		piece("Panel", t, 9.8, pitch - 1.4, 15.2, 0, 0.35, C.Panel, PLASTIC)
		-- The face is folded: two wedges meeting in a raised ridge, so each half catches the light
		-- differently.
		local fold = (pitch - 2.6) / 2
		for _, side in { -1, 1 } do
			part({
				class = "WedgePart",
				name = "PanelFace",
				size = Vector3.new(14, 0.6, fold),
				cframe = frame * CFrame.new(t + side * fold / 2, FLOOR_Y + 9.8, -0.65) * CFrame.fromMatrix(
					Vector3.zero,
					Vector3.new(0, -side, 0),
					Vector3.new(0, 0, -1),
					Vector3.new(-side, 0, 0)
				),
				color = C.PanelFace,
				canCollide = false,
				noQuery = true,
				castShadow = false,
				parent = Decor,
			})
		end
		if i < w.panels then
			local edge = t + pitch / 2
			if i % 2 == 0 or w.panels == 5 then
				piece("LightStrip", edge, 9.8, 0.35, 13, 0, 0.3, C.Glow, NEON)
				for _, side in { -1, 1 } do
					piece("Fin", edge + side * 0.4, 9.8, 0.2, 15.2, 0, 0.7, C.Gold, GILT)
				end
			else
				piece("Fin", edge, 9.8, 0.3, 15.2, 0, 0.7, C.Gold, GILT)
			end
		end
	end
end

-- A faceted gold crown on a glowing disc, on the wall behind the host.
local crownAt = CFrame.new(0, FLOOR_Y + 12, Z_MAX - 0.97)
local function wallDisc(name, r, depth, out, color, material)
	part({
		name = name,
		shape = Enum.PartType.Cylinder,
		size = Vector3.new(depth, r * 2, r * 2),
		cframe = crownAt * CFrame.new(0, 0, -(out + depth / 2)) * CFrame.Angles(0, math.rad(90), 0),
		color = color,
		material = material,
		canCollide = false,
		noQuery = true,
		castShadow = false,
		parent = Decor,
	})
end
wallDisc("CrownGlow", 4.2, 0.15, 0, C.Violet, NEON)
wallDisc("CrownPlate", 3.95, 0.3, 0.15, C.Wall, PLASTIC)
block("Crown", Vector3.new(4.4, 0.7, 0.5), crownAt * CFrame.new(0, -1.5, -0.7), C.Gold, GILT, Decor)
for _, point in { { -1.6, 1.2, 2 }, { 0, 1.5, 2.8 }, { 1.6, 1.2, 2 } } do
	local x, width, h = point[1], point[2], point[3]
	-- Each point is two wedges back to back.
	for _, s in { -1, 1 } do
		part({
			class = "WedgePart",
			name = "Crown",
			size = Vector3.new(0.5, h, width / 2),
			cframe = crownAt * CFrame.new(x + s * width / 4, -1.05 + h / 2, -0.7) * CFrame.fromMatrix(
				Vector3.zero,
				Vector3.new(0, 0, s),
				Vector3.new(0, 1, 0),
				Vector3.new(-s, 0, 0)
			),
			color = C.Gold,
			material = GILT,
			canCollide = false,
			noQuery = true,
			castShadow = false,
			parent = Decor,
		})
	end
	block(
		"CrownGem",
		Vector3.new(0.5, 0.5, 0.4),
		crownAt * CFrame.new(x, -0.7 + h, -0.7) * CFrame.Angles(0, 0, math.rad(45)),
		C.Violet,
		NEON,
		Decor
	)
end

---------------------------------------------------------------- carpet and inlay
disc("CarpetTrim", 27.4, 0.06, FLOOR_Y + 0.06, C.Gold, GILT, Decor)
disc("Carpet", 27, 0.12, FLOOR_Y + 0.12, C.Carpet, PLASTIC, Structure)
disc("TableRugTrim", 15.3, 0.18, FLOOR_Y + 0.18, C.Gold, GILT, Decor)
disc("TableRug", 15, 0.24, FLOOR_Y + 0.24, C.Rug, PLASTIC, Structure)
local RUG_Y = FLOOR_Y + 0.24

---------------------------------------------------------------- the table
local TABLE_TOP = FLOOR_Y + 3.3
disc("Base", 4.6, 0.3, RUG_Y + 0.3, C.Gold, GILT, TableModel)
disc("Foot", 4.2, 0.3, RUG_Y + 0.6, C.Leather, PLASTIC, TableModel)
disc("Pedestal", 2.8, 1.26, RUG_Y + 1.86, C.LeatherRaised, PLASTIC, TableModel)
disc("Underside", 8.4, 0.3, TABLE_TOP - 0.9, C.Leather, PLASTIC, TableModel)
disc("UnderGlow", 9, 0.12, TABLE_TOP - 0.78, C.Violet, NEON, TableModel)
disc("GoldBand", 9.6, 0.2, TABLE_TOP - 0.58, C.Gold, GILT, TableModel)
disc("RailSide", 9.5, 0.4, TABLE_TOP - 0.18, C.Leather, PLASTIC, TableModel, true)
disc("Rail", 9.25, 0.16, TABLE_TOP - 0.02, C.LeatherRaised, PLASTIC, TableModel)
disc("FeltTrim", 8.35, 0.02, TABLE_TOP, C.GoldTable, GILT, TableModel)
disc("Felt", 8.2, 0.02, TABLE_TOP + 0.02, C.Felt, PLASTIC, TableModel)
disc("FeltRing", 5.9, 0.01, TABLE_TOP + 0.03, C.FeltLine, PLASTIC, TableModel)
disc("FeltCentre", 5.65, 0.01, TABLE_TOP + 0.04, C.Felt, PLASTIC, TableModel)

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
	-- A backrest of three facets, wrapped slightly round the player; they meet at their inner edges.
	local bend = math.rad(20)
	local function facet(side: number)
		if side == 0 then
			return look * CFrame.new(0, 0, 1.58)
		end
		return look
			* CFrame.new(side * 0.8, 0, 1.38)
			* CFrame.Angles(0, side * bend, 0)
			* CFrame.new(side * 0.4, 0, 0.2)
	end
	local back
	for _, side in { 0, -1, 1 } do
		local tall = if side == 0 then h else h - 0.5
		local width = if side == 0 then 1.6 else 0.8
		local panel = part({
			name = if side == 0 then "Back" else "BackWing",
			size = Vector3.new(width, tall, 0.4),
			cframe = facet(side) * CFrame.new(0, tall / 2 - 0.3, 0),
			color = if side == 0 then opts.raised else opts.leather,
			castShadow = side == 0,
			parent = seat,
		})
		back = back or panel
		if side == 0 or not opts.simple then
			block(
				"BackTrim",
				Vector3.new(width, 0.14, 0.4),
				facet(side) * CFrame.new(0, tall - 0.23, 0),
				C.Gold,
				GILT,
				seat
			)
		end
	end
	if opts.host then
		for _, x in { -0.55, 0, 0.55 } do
			block(
				"Finial",
				Vector3.new(0.34, 0.34, 0.34),
				facet(0) * CFrame.new(x, h + 0.08, 0) * CFrame.Angles(0, 0, math.rad(45)),
				C.Gold,
				GILT,
				seat
			)
		end
	end
	-- A gold post on a round foot. SeatStyles keeps every part named "Leg" under shop chairs.
	local legHeight = seatPos.Y - 0.3 - opts.groundY
	for _, leg in { { 0.12, 2, 0 }, { legHeight - 0.12, 0.6, 0.12 } } do
		part({
			name = "Leg",
			shape = Enum.PartType.Cylinder,
			size = Vector3.new(leg[1], leg[2], leg[2]),
			cframe = CFrame.new(seatPos.X, opts.groundY + leg[3] + leg[1] / 2, seatPos.Z)
				* CFrame.Angles(0, 0, math.rad(90)),
			color = C.GoldFoot,
			material = GILT,
			canCollide = false,
			noQuery = true,
			castShadow = false,
			parent = seat,
		})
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
		groundY = RUG_Y,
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
	-- A gold frame of four strips lying on the felt (one sheet under another would flicker).
	for _, side in { -1, 1 } do
		for _, strip in
			{
				{ Vector3.new(2.2, 0.02, 0.07), Vector3.new(0, 0, side * 0.665) },
				{ Vector3.new(0.07, 0.02, 1.26), Vector3.new(side * 1.065, 0, 0) },
			}
		do
			block("CardOutline", strip[1], cardLook * CFrame.new(strip[2]), C.GoldTable, GILT, TableModel)
		end
	end
end

-- Dealer spot and chip tray on the dealer side.
local dealerPos = around(180, 10.6, FLOOR_Y)
marker("DealerSpot", lookAt(dealerPos, Vector3.new(0, FLOOR_Y, 0)), Vector3.new(2, 0.2, 2))
part({
	name = "DealerStep",
	size = Vector3.new(4, 0.3, 3),
	cframe = lookAt(dealerPos + Vector3.new(0, 0.39, 0), Vector3.new(0, FLOOR_Y + 0.39, 0)),
	color = C.Leather,
	parent = TableModel,
})
local trayPos = around(180, 7.6, TABLE_TOP + 0.2)
local trayLook = lookAt(trayPos, Vector3.new(0, trayPos.Y, 0))
marker("ChipTray", trayLook, Vector3.new(4.4, 0.3, 1.2))
part({
	name = "ChipTray",
	size = Vector3.new(4.4, 0.3, 1.2),
	cframe = trayLook * CFrame.new(0, 0.1, 0),
	color = C.Leather,
	parent = TableModel,
})
part({
	name = "ChipTrayTrim",
	size = Vector3.new(4.6, 0.12, 1.4),
	cframe = trayLook * CFrame.new(0, -0.11, 0),
	color = C.GoldTable,
	material = GILT,
	parent = TableModel,
})

-- Audience: two tiers of 8 armchairs facing the table, behind the host seat.
-- Two faceted steps. Each has a gold nosing on top of its front edge and a violet strip below it.
local function riser(name, inner, outer, height, foot)
	for k = -4, 3 do
		local a0, a1 = k * 15, (k + 1) * 15
		sector(
			name,
			a0,
			a1,
			inner,
			outer,
			FLOOR_Y + height,
			height - foot,
			C.Leather,
			PLASTIC,
			Structure,
			true
		)
		local half = math.rad(7.5)
		local front = CFrame.Angles(0, math.rad((a0 + a1) / 2), 0) * CFrame.new(0, 0, inner * math.cos(half))
		local width = 2 * inner * math.sin(half)
		block(
			name .. "Edge",
			Vector3.new(width, 0.08, 0.3),
			front * CFrame.new(0, FLOOR_Y + height + 0.04, 0.15),
			C.Gold,
			GILT,
			Decor
		)
		block(
			name .. "Glow",
			Vector3.new(width - 0.4, 0.12, 0.08),
			front * CFrame.new(0, FLOOR_Y + height - 0.3, -0.04),
			C.Violet,
			NEON,
			Decor
		)
	end
end
riser("RiserFront", 17, 21, 0.8, 0.12)
riser("RiserBack", 21, 26.5, 2.2, 0.12)

local spot = 0
for row, spec in
	{
		{ radius = 19, y = FLOOR_Y + 0.8 + 1.8 },
		{ radius = 23.5, y = FLOOR_Y + 2.2 + 1.8 },
	}
do
	for k = 0, 7 do
		spot += 1
		local angle = -52.5 + k * 15
		local seat = chair(AudienceSpots, `Spot_{spot}`, around(angle, spec.radius, spec.y), Vector3.zero, {
			leather = C.Velvet,
			raised = C.VelvetRaised,
			backHeight = 2.8,
			simple = true,
			groundY = spec.y - 1.8,
		})
		seat:SetAttribute("HR_Index", spot)
		seat:SetAttribute("HR_Row", row)
	end
end

---------------------------------------------------------------- chandelier and lights
local chandelierY = FLOOR_Y + HEIGHT - 6
-- Two faceted gold rings with a warm light band underneath, hung on thin rods.
for _, ring in { { 5.6, 12, 0 }, { 3.2, 8, 1.6 } } do
	local r, sides, lift = ring[1], ring[2], ring[3]
	local step = 360 / sides
	-- Facets are as long as their inner edge, so neighbours touch there and never cross.
	local width = 2 * (r - 0.3) * math.tan(math.rad(step / 2))
	for i = 1, sides do
		local at = CFrame.Angles(0, math.rad(i * step), 0) * CFrame.new(0, chandelierY + lift, r)
		block("Chandelier", Vector3.new(width, 0.5, 0.6), at, C.Gold, GILT, Decor)
		block(
			"ChandelierGlow",
			Vector3.new(width - 0.1, 0.2, 0.4),
			at * CFrame.new(0, -0.35, 0),
			C.Glow,
			NEON,
			Decor
		)
		if i % 4 == 0 then
			local top = FLOOR_Y + HEIGHT - 1.3
			local bottom = chandelierY + lift + 0.25
			block(
				"ChandelierRod",
				Vector3.new(0.12, top - bottom, 0.12),
				CFrame.Angles(0, math.rad(i * step), 0) * CFrame.new(0, (top + bottom) / 2, r),
				C.GoldDark,
				GILT,
				Decor
			)
		end
	end
end
-- The table's key light hangs below the chandelier, so the rings don't shadow the table.
local key = marker("TableKey", CFrame.new(0, chandelierY - 1, 0))
key.Parent = Decor
light(key, "SpotLight", {
	Color = C.Warm,
	Brightness = 2.1,
	Range = 40,
	Angle = 100,
	Face = Enum.NormalId.Bottom,
	Shadows = true,
})
-- Purple accents from both sides, so dark leather and avatars separate from the walls.
for _, side in { -1, 1 } do
	local accent = marker("Accent", CFrame.new(side * 24, FLOOR_Y + 16, 4))
	accent.Parent = Decor
	light(accent, "PointLight", { Color = C.Violet, Brightness = 0.4, Range = 30, Shadows = false })
end
-- Warm wash on the walls, well away from them so it spreads evenly. A few wide lights instead of one per lamp keeps the room cheap to draw.
for _, at in { { -19, 19 }, { 19, 19 }, { -19, -15 }, { 19, -15 }, { 0, 22 } } do
	local wash = marker("Wash", CFrame.new(at[1], FLOOR_Y + 14, at[2]))
	wash.Parent = Decor
	light(wash, "PointLight", { Color = C.Warm, Brightness = 0.65, Range = 28, Shadows = false })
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
