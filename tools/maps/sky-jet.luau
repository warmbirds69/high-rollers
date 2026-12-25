--!nonstrict
-- Builds assets/maps/SkyJet.rbxm: the cabin of a private jet flying through a storm at night.
-- Run from the repo root:  lune run tools/maps/sky-jet
-- The nose is towards -Z (behind the room camera), so the clouds slide towards +Z.

local roblox = require("@lune/roblox")
local Kit = require("./kit")

local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local UDim2, Vector2 = roblox.UDim2, roblox.Vector2
local hex, yaw = Kit.hex, Kit.yaw
local PLASTIC, METAL, NEON = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Neon
local WOOD, GLASS, CARPET = Enum.Material.Wood, Enum.Material.Glass, Enum.Material.Carpet
local LEATHER, MARBLE = Enum.Material.SmoothPlastic, Enum.Material.Marble
local FLOOR_Y = Kit.FLOOR_Y

local room = Kit.new("SkyJet")
local mesh, block, ball = room.mesh, room.block, room.ball
local Decor, Structure = room.Decor, room.Structure

local CREAM, CREAM_SOFT, BRASS = hex("#b4a184"), hex("#c7b79e"), hex("#c9a065")
local WALNUT, NAVY, WARM = hex("#4a2b1a"), hex("#141f3c"), hex("#e0b084")
local WALL_X, MID_Z = 16.6, 2.25

local t = {
	felt = hex("#13224a"),
	line = hex("#d6ae66"),
	lineMaterial = PLASTIC,
	rail = hex("#d9c5a2"),
	trim = BRASS,
	apron = WALNUT,
	apronMaterial = WOOD,
	drum = hex("#d8ccb6"),
	drumMaterial = MARBLE,
	tray = hex("#2b170c"),
	chips = { hex("#1c2f63"), hex("#7a1b2e"), hex("#efe3cb") },
	stone = WALNUT,
	stoneMaterial = WOOD,
	glow = WARM,
	hide = CREAM_SOFT,
	soft = hex("#cbb48f"),
	hostHide = NAVY,
	hostSoft = hex("#22315c"),
	drinks = { hex("#e2963f"), hex("#8c1f33"), hex("#f0d9a0") },
}
room.table(t)
room.chairs(t)
room.dealer(t, false)

---------------------------------------------------------------- cabin
block(
	"Floor",
	Vector3.new(34, 1, 56),
	CFrame.new(0, FLOOR_Y - 0.5, MID_Z),
	hex("#2a2f45"),
	CARPET,
	Structure,
	true
)
room.disc("RugEdge", 15.4, 0.05, FLOOR_Y + 0.04, BRASS, METAL, Decor)
room.disc("Rug", 15.15, 0.1, FLOOR_Y + 0.07, hex("#c9b798"), CARPET, Structure)
room.disc("RugLine", 12.7, 0.02, FLOOR_Y + 0.09, BRASS, METAL, Decor)
room.disc("RugCentre", 12.55, 0.02, FLOOR_Y + 0.11, hex("#1a2440"), CARPET, Decor)

for _, turn in { 0, 180 } do
	local side = CFrame.new(0, 0, MID_Z) * yaw(turn)
	mesh("JetWall", side, CREAM, PLASTIC, Structure)
	mesh("JetShoulder", side, hex("#857356"), PLASTIC, Structure, { doubleSided = true })
	mesh("JetWindowRings", side, BRASS, METAL)
	mesh("JetLampGlow", side, hex("#ffe0b0"), NEON)
	mesh("JetLampCaps", side, BRASS, METAL)
	mesh("JetLedge", side, WALNUT, WOOD, Structure)
	mesh("JetLedgeTop", side, hex("#e6dac4"), MARBLE)
	mesh("JetTrim", side, BRASS, METAL)
	mesh("JetGlow", side, WARM, NEON)
	mesh("JetRibs", side, BRASS, METAL)
	local pane = block(
		"WindowGlass",
		Vector3.new(0.06, 6.4, 50),
		side * CFrame.new(WALL_X + 0.75, 6.35, 0),
		hex("#6f96d8"),
		PLASTIC, -- not Glass: that hides the rain behind it
		Structure
	)
	pane.Transparency = 0.9
	block("CeilingGlow", Vector3.new(0.16, 0.12, 55), side * CFrame.new(8.9, 14.68, 0), WARM, NEON)
	for _, z in { -8.5, 8.5 } do
		room.lamp("WindowLamp", "PointLight", (side * CFrame.new(WALL_X - 1.6, 7.1, z)).Position, {
			Color = WARM,
			Brightness = 0.35,
			Range = 15,
		})
	end
end
block("Ceiling", Vector3.new(18.6, 0.5, 56), CFrame.new(0, 15.02, MID_Z), hex("#8b7a62"), PLASTIC, Structure)
mesh("JetRingBrass", CFrame.new(0, 14.5, 0), BRASS, METAL)
mesh("JetRingGlow", CFrame.new(0, 14.45, 0), hex("#ffe3b6"), NEON):SetAttribute("HR_Ambient", "Breathe")
-- Behind the camera: the cockpit door.
block("FrontBulkhead", Vector3.new(34, 15.4, 0.6), CFrame.new(0, 7.6, -25.6), WALNUT, WOOD, Structure)
block("CockpitDoor", Vector3.new(6, 11, 0.3), CFrame.new(0, 5.7, -25.2), CREAM_SOFT, LEATHER)

---------------------------------------------------------------- rear bulkhead
local BACK = 29
block("Bulkhead", Vector3.new(34, 15.4, 0.8), CFrame.new(0, 7.6, BACK + 0.4), WALNUT, WOOD, Structure)
for _, x in { -15.8, -5.2, 5.2, 15.8 } do
	block("BulkheadTrim", Vector3.new(0.14, 15, 0.16), CFrame.new(x, 7.5, BACK - 0.05), BRASS, METAL)
end
room.emblem("EmblemWings", CFrame.new(0, 10.7, BACK - 0.2), 3.4, hex("#e6b860"), METAL)

-- The left screen reads calm or TURBULENCE (RoomMotion); the right one is the flight map.
local INK, AMBER = hex("#081226"), hex("#ffb648")
local seatBelt = room.screen(
	"SeatBeltScreen",
	Vector3.new(8.2, 5, 0.3),
	CFrame.new(10.5, 10.4, BACK - 0.2),
	Vector2.new(820, 500),
	1.2,
	INK
)
room.motion(seatBelt.Parent.Parent, "SeatBelt")
for _, page in
	{
		{ "Calm", "SMOOTH SKIES", "ENJOY YOUR FLIGHT", hex("#9cc8ff"), true },
		{ "Rough", "TURBULENCE", "FASTEN YOUR SEAT BELT", AMBER, false },
	}
do
	local frame = Kit.make("Frame", {
		Name = page[1],
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.92, 0.88),
		BackgroundTransparency = 1,
		Visible = page[5],
	}, seatBelt)
	Kit.make("UIStroke", { Color = page[4], Thickness = 8 }, frame)
	room.text(frame, page[2], page[4], UDim2.fromScale(0.5, 0.4), UDim2.fromScale(0.86, 0.26))
	room.text(frame, page[3], hex("#eaf1ff"), UDim2.fromScale(0.5, 0.66), UDim2.fromScale(0.8, 0.14))
end

local map = room.screen(
	"FlightMap",
	Vector3.new(8.2, 5, 0.3),
	CFrame.new(-10.5, 10.4, BACK - 0.2),
	Vector2.new(820, 500),
	1.2,
	INK
)
for i = 1, 12 do
	Kit.make("Frame", {
		Name = "Grid",
		Position = UDim2.fromScale(i / 13, 0),
		Size = roblox.UDim2.new(0, 2, 1, 0),
		BackgroundColor3 = hex("#17305c"),
		BorderSizePixel = 0,
	}, map)
	if i <= 7 then
		Kit.make("Frame", {
			Name = "Grid",
			Position = UDim2.fromScale(0, i / 8),
			Size = roblox.UDim2.new(1, 0, 0, 2),
			BackgroundColor3 = hex("#17305c"),
			BorderSizePixel = 0,
		}, map)
	end
end
for _, land in
	{
		{ 0.16, 0.62, 0.24, 0.3 },
		{ 0.42, 0.74, 0.2, 0.26 },
		{ 0.62, 0.5, 0.17, 0.34 },
		{ 0.86, 0.42, 0.2, 0.3 },
	}
do
	local isle = Kit.make("Frame", {
		Name = "Land",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(land[1], land[2]),
		Size = UDim2.fromScale(land[3], land[4]),
		BackgroundColor3 = hex("#183869"),
		BorderSizePixel = 0,
	}, map)
	Kit.make("UICorner", { CornerRadius = roblox.UDim.new(0.45, 0) }, isle)
end
for i = 0, 20 do
	local p = i / 20
	local dot = Kit.make("Frame", {
		Name = "Route",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.1 + 0.8 * p, 0.78 - 1.9 * p * (1 - p) - 0.38 * p),
		Size = UDim2.fromOffset(if i == 12 then 26 else 12, if i == 12 then 26 else 12),
		BackgroundColor3 = if i == 12 then hex("#ffffff") else hex("#f0cd8a"),
		BorderSizePixel = 0,
		ZIndex = 3,
	}, map)
	Kit.make("UICorner", { CornerRadius = roblox.UDim.new(1, 0) }, dot)
end
room.text(map, "41,000 FT", hex("#cfe0ff"), UDim2.fromScale(0.2, 0.12), UDim2.fromScale(0.32, 0.12))

---------------------------------------------------------------- audience: two rows of captain's chairs
block("RearStep", Vector3.new(30.4, 0.9, 7.4), CFrame.new(0, FLOOR_Y + 0.45, 25.2), WALNUT, WOOD, Structure)
block("RearStepGlow", Vector3.new(30.4, 0.1, 0.1), CFrame.new(0, FLOOR_Y + 0.62, 21.46), WARM, NEON)
block("RearStepTrim", Vector3.new(30.4, 0.12, 0.14), CFrame.new(0, FLOOR_Y + 0.86, 21.46), BRASS, METAL)
local SCALE = 0.96
local spot = 0
for row, spec in { { 17.6, FLOOR_Y }, { 24.2, FLOOR_Y + 0.9 } } do
	for i = 0, 7 do
		spot += 1
		local x = (3.5 - i) * -3.76
		local foot = Vector3.new(x, spec[2], spec[1])
		local seat =
			room.audienceSeat(spot, row, foot + Vector3.new(0, 1.76, 0), Vector3.new(x, 0, spec[1] - 10))
		local at = CFrame.new(foot)
		local opts = { scale = SCALE, name = "Leg" }
		mesh("JetSeatBody", at, CREAM_SOFT, LEATHER, seat, { scale = SCALE, shadow = true })
		mesh("JetSeatPillow", at, hex("#beac94"), LEATHER, seat, { scale = SCALE })
		mesh("JetSeatWood", at, WALNUT, WOOD, seat, { scale = SCALE })
		mesh("JetSeatBase", at, NAVY, LEATHER, seat, opts)
		mesh("JetSeatBrass", at, BRASS, METAL, seat, opts)
	end
end

---------------------------------------------------------------- outside
local outside = room.folder("Outside", Decor)
for _, turn in { 0, 180 } do
	-- Turned over rather than round for the left, so both wings sweep back.
	local at = CFrame.Angles(0, 0, math.rad(turn)) * CFrame.new(20, if turn == 0 then -1.5 else 1.5, 9)
	mesh("JetWing", at, hex("#8a97b4"), METAL, outside)
	ball(
		"Beacon",
		0.6,
		(at * CFrame.new(75, if turn == 0 then 1 else -1, 15)).Position,
		if turn == 0 then hex("#ff3a3a") else hex("#36ff7a"),
		NEON,
		outside
	):SetAttribute("HR_Ambient", "Blink")
end
local seed = 9
local function random()
	seed = (seed * 16807) % 2147483647
	return seed / 2147483647
end
for i = 1, 22 do
	local side = if i % 2 == 0 then 1 else -1
	local shade = 0.5 + random() * 0.9
	local cloud = mesh(
		"Cloud",
		CFrame.new(side * (125 + random() * 90), -42 + random() * 52, -150 + random() * 330)
			* yaw(random() * 360),
		roblox.Color3.fromRGB(math.floor(44 * shade), math.floor(56 * shade), math.floor(88 * shade)),
		PLASTIC,
		outside,
		{ scale = 1 + random() * 1.3 }
	)
	room.motion(cloud, "Drift", { From = -170, To = 190, Speed = 34 + random() * 16 })
end
-- Lightning: hidden until it strikes. Each bolt lights the cabin from its own side.
for _, spec in
	{
		-- Each stands where the room camera looks at it through a window.
		{ "BoltA", -81, 8, 50 },
		{ "BoltB", -74, 8, 88 },
		{ "BoltA", 51, 8, 47 },
		{ "BoltB", 58, 8, 94 },
	}
do
	local at = CFrame.new(spec[2], spec[3], spec[4])
	local bolt = mesh(spec[1], at, hex("#d5e2ff"), NEON, outside, { transparency = 1, name = "Bolt" })
	room.motion(bolt, "Bolt", { Side = if spec[2] > 0 then 1 else -1 })
end
for _, side in { -1, 1 } do
	local flash = room.lamp("BoltLight", "SpotLight", Vector3.new(side * 26, 11, 14), {
		Color = hex("#a9c6ff"),
		Brightness = 0,
		Range = 60,
		Angle = 95,
		Face = if side > 0 then Enum.NormalId.Left else Enum.NormalId.Right,
	})
	room.motion(flash, "BoltLight", { Side = side })
	-- Rain streaking back past the windows.
	local rain = room.marker("Rain", CFrame.new(side * 21, 6.5, -20), Vector3.new(4, 8, 1), Decor)
	Kit.make("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = roblox.ColorSequence.new(hex("#bcd0f5")),
		Size = Kit.curve({ { 0, 0.5 }, { 1, 0.5 } }),
		Squash = Kit.curve({ { 0, 2 }, { 1, 2 } }),
		Transparency = Kit.curve({ { 0, 0.25 }, { 1, 0.5 } }),
		Lifetime = roblox.NumberRange.new(0.5, 0.6),
		Speed = roblox.NumberRange.new(95, 120),
		Rate = 110,
		EmissionDirection = Enum.NormalId.Back,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		SpreadAngle = Vector2.new(2, 4),
		LightEmission = 1,
		LightInfluence = 0,
	}, rain)
end

---------------------------------------------------------------- lights
room.lamp("TableKey", "SpotLight", Vector3.new(0, 14, -1), {
	Color = hex("#ffe2bd"),
	Brightness = 0.9,
	Range = 34,
	Angle = 110,
	Face = Enum.NormalId.Bottom,
	Shadows = true,
}):SetAttribute("HR_Ambient", "Key")
room.lamp("RingLight", "PointLight", Vector3.new(0, 12.6, 0), { Color = WARM, Brightness = 0.3, Range = 20 })
for _, z in { -16, 21 } do
	room.lamp(
		"CabinLight",
		"PointLight",
		Vector3.new(0, 12, z),
		{ Color = WARM, Brightness = 0.36, Range = 24 }
	)
end

room.camera(Vector3.new(5, 12, -20.5), Vector3.new(-1.2, 5, 5))
room.save(Vector3.new(-10, FLOOR_Y + 0.1, -20), {
	"RugLine",
	"JetRibs",
	"JetLampCaps",
	"BulkheadTrim",
	"Rain",
	"Cloud",
})
