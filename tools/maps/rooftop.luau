--!nonstrict
-- Builds assets/maps/Rooftop.rbxm: a penthouse roof at night with a glowing pool, string
-- lights, a fire pit, a DJ and helicopters over the city.
-- Run from the repo root:  lune run tools/maps/rooftop

local roblox = require("@lune/roblox")
local Kit = require("./kit")

local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local UDim2, Vector2 = roblox.UDim2, roblox.Vector2
local hex, yaw = Kit.hex, Kit.yaw
local PLASTIC, METAL, NEON = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Neon
local GLASS, CARPET, MARBLE = Enum.Material.Glass, Enum.Material.Carpet, Enum.Material.Marble
local LEATHER, SLATE = Enum.Material.SmoothPlastic, Enum.Material.Slate
local FLOOR_Y = Kit.FLOOR_Y

local room = Kit.new("Rooftop")
local mesh, block, drum, ball = room.mesh, room.block, room.drum, room.ball
local Decor, Structure = room.Decor, room.Structure

local PINK, CYAN, AMBER = hex("#ff2f86"), hex("#1fd9ee"), hex("#ffb25e")
local COPPER, INK, STONE = hex("#8a5c44"), hex("#1a1826"), hex("#34323f")
local HOME = CFrame.new()

local t = {
	felt = hex("#74094f"),
	line = hex("#35c9dc"),
	lineMaterial = NEON,
	rail = hex("#1b1924"),
	trim = hex("#94674c"),
	apron = INK,
	apronMaterial = PLASTIC,
	drum = hex("#4b4760"),
	drumMaterial = MARBLE,
	tray = hex("#0e0d15"),
	chips = { PINK, hex("#141226"), CYAN },
	stone = hex("#2b2937"),
	stoneMaterial = MARBLE,
	glow = PINK,
	hide = hex("#1f1d2a"),
	soft = hex("#a82a50"),
	hostHide = hex("#1f1d2a"),
	hostSoft = hex("#0fa3b8"),
	sofa = hex("#0a6478"),
	sofaBack = hex("#0c7488"),
	sofaBase = INK,
	drinks = { hex("#ff5a9d"), hex("#28d3e8"), hex("#ffb84a") },
}
room.table(t)
room.chairs(t)
room.sofas(t)
room.dealer(t, true)

---------------------------------------------------------------- roof
block("Deck", Vector3.new(44, 1.2, 62), CFrame.new(7, FLOOR_Y - 0.6, 3), STONE, MARBLE, Structure, true).Reflectance =
	0.06
block("Building", Vector3.new(60, 60, 62), CFrame.new(-1, -31.5, 3), hex("#14131d"), PLASTIC, Structure)
room.disc("RugRing", 15.1, 0.04, FLOOR_Y + 0.05, PINK, NEON, Decor)
room.disc("Rug", 14.85, 0.1, FLOOR_Y + 0.08, hex("#231d3a"), CARPET, Structure)

-- The pool, level with the deck and running to the edge.
local POOL = Vector3.new(-22.6, 0, 6)
block(
	"PoolFloor",
	Vector3.new(14.7, 0.4, 50),
	CFrame.new(POOL + Vector3.new(0, -0.6, 0)),
	hex("#0a7f9e"),
	NEON,
	Structure
)
for i = 0, 1 do
	local net = mesh(
		"PoolLight",
		CFrame.new(POOL + Vector3.new(0, -0.33, -12.5 + i * 25)),
		hex("#58c9dc"),
		NEON,
		Decor,
		{ stretch = Vector3.new(14.2 / 12, 1, 25 / 24), doubleSided = true }
	)
	room.motion(net, "Sway", { Reach = 0.35, Every = 7 + i })
end
local water =
	block("PoolWater", Vector3.new(14.7, 0.1, 50), CFrame.new(POOL), hex("#37c5dc"), GLASS, Structure)
water.Transparency = 0.55
water.Reflectance = 0.12
local COPING = hex("#e6e0ea")
block("Coping", Vector3.new(0.9, 0.5, 50.6), CFrame.new(-15.1, 0.05, 6), COPING, PLASTIC)
block("Coping", Vector3.new(15.4, 0.5, 0.9), CFrame.new(-22.6, 0.05, -19.2), COPING, PLASTIC)
block("Coping", Vector3.new(15.4, 0.5, 0.9), CFrame.new(-22.6, 0.05, 31.2), COPING, PLASTIC)
block("Coping", Vector3.new(0.35, 0.4, 50.6), CFrame.new(-30, -0.05, 6), COPING, PLASTIC)
block("PoolStrip", Vector3.new(0.08, 0.1, 50), CFrame.new(-14.62, 0.24, 6), CYAN, NEON)
for _, z in { -12, 4, 20 } do
	room.lamp(
		"PoolGlow",
		"PointLight",
		Vector3.new(-19.5, 2.2, z),
		{ Color = CYAN, Brightness = 0.7, Range = 20 }
	)
end
for i, spec in { { -20.4, 4.5, PINK, 1 }, { -24.5, 13.5, hex("#ffb52e"), 1.1 }, { -23, -8, CYAN, 0.95 } } do
	local float = Kit.make("Model", { Name = "SwimRing" }, Decor)
	local at = CFrame.new(spec[1], 0.25, spec[2]) * yaw(i * 40)
	local ring = mesh("FloatA", at, spec[3], PLASTIC, float, { scale = spec[4] })
	mesh("FloatB", at, hex("#f6f2f7"), PLASTIC, float, { scale = spec[4] })
	float.PrimaryPart = ring
	room.motion(float, "Bob", { Roll = 2.5, Lift = 0.08, Every = 4 + i })
end

-- Glass rail round the open edges.
for _, spec in { { 44, 7, 33.4, 0 }, { 62, 28.7, 3, 90 } } do
	local width = spec[1]
	local at = CFrame.new(spec[2], 0, spec[3]) * yaw(spec[4])
	block("RailTop", Vector3.new(width, 0.12, 0.18), at * CFrame.new(0, 3.7, 0), COPPER, METAL)
	block(
		"RailGlass",
		Vector3.new(width, 3.3, 0.08),
		at * CFrame.new(0, 2, 0),
		hex("#a8c8ff"),
		GLASS,
		Structure
	).Transparency =
		0.88
	block("RailGlow", Vector3.new(width, 0.1, 0.12), at * CFrame.new(0, 0.32, -0.1), PINK, NEON)
	for i = 0, math.floor(width / 5.5) do
		block(
			"RailPost",
			Vector3.new(0.12, 3.5, 0.14),
			at * CFrame.new(-width / 2 + i * 5.5, 1.95, 0),
			COPPER,
			METAL
		)
	end
end

---------------------------------------------------------------- fire pit
local fire = Vector3.new(21.8, FLOOR_Y, 7.5)
mesh("FireBowl", CFrame.new(fire), hex("#4a4552"), SLATE, Decor, { shadow = true })
mesh("FireTrim", CFrame.new(fire), COPPER, METAL)
mesh("FireStones", CFrame.new(fire), hex("#1a1210"), SLATE)
mesh("FireEmbers", CFrame.new(fire), hex("#e0511a"), NEON):SetAttribute("HR_Ambient", "Fire")
room.lamp("FireLight", "PointLight", fire + Vector3.new(-0.5, 3.6, 0), {
	Color = hex("#ff7a2c"),
	Brightness = 3,
	Range = 24,
}):SetAttribute("HR_Ambient", "Fire")
local flames =
	room.marker("Flames", CFrame.new(fire + Vector3.new(0, 1.6, 0)), Vector3.new(2.6, 0.1, 2.6), Decor)
Kit.make("ParticleEmitter", {
	Texture = "rbxasset://textures/particles/fire_main.dds",
	Color = roblox.ColorSequence.new(hex("#ffb85a"), hex("#ff4a1c")),
	Size = Kit.curve({ { 0, 2.4 }, { 0.4, 2.9 }, { 1, 0.4 } }),
	Transparency = Kit.curve({ { 0, 0.45 }, { 0.3, 0.05 }, { 1, 1 } }),
	Lifetime = roblox.NumberRange.new(0.7, 1.2),
	Speed = roblox.NumberRange.new(2.6, 4.4),
	Rate = 55,
	LightEmission = 1,
	LightInfluence = 0,
	RotSpeed = roblox.NumberRange.new(-60, 60),
	Rotation = roblox.NumberRange.new(0, 360),
	SpreadAngle = Vector2.new(6, 6),
}, flames)
Kit.make("ParticleEmitter", {
	Name = "Sparks",
	Texture = "rbxasset://textures/particles/sparkles_main.dds",
	Color = roblox.ColorSequence.new(hex("#ffb060")),
	Size = Kit.curve({ { 0, 0.14 }, { 1, 0 } }),
	Lifetime = roblox.NumberRange.new(1.4, 2.6),
	Speed = roblox.NumberRange.new(3, 6),
	Rate = 7,
	LightEmission = 1,
	LightInfluence = 0,
	SpreadAngle = Vector2.new(18, 18),
}, flames)
for _, spec in { { 178, 6.2 }, { 232, 5.6 } } do
	local a = math.rad(spec[1])
	local at = CFrame.new(fire + Vector3.new(math.sin(a) * spec[2], 0, math.cos(a) * spec[2]))
		* CFrame.Angles(0, a, 0)
	mesh("ArmchairBody", at, hex("#67606c"), LEATHER, Decor, { shadow = true })
	mesh("ArmchairSeat", at, hex("#b8452f"), LEATHER)
	mesh("ArmchairBase", at, COPPER, METAL)
end

---------------------------------------------------------------- DJ booth
local booth = CFrame.new(0, 1.9, 29.6)
block("BoothBody", Vector3.new(11, 3.6, 2.2), booth * CFrame.new(0, 1.8, 0), hex("#12111d"), PLASTIC)
block("BoothTop", Vector3.new(11.3, 0.16, 2.5), booth * CFrame.new(0, 3.65, 0), COPPER, METAL)
block("BoothFloor", Vector3.new(24, 0.4, 5.6), CFrame.new(0, 1.7, 30.6), INK, PLASTIC, Structure, true)
local bars = room.screen(
	"Equaliser",
	Vector3.new(10.4, 3.1, 0.1),
	booth * CFrame.new(0, 1.8, -1.16),
	Vector2.new(832, 248),
	1.6,
	hex("#05050a")
)
room.motion(bars.Parent.Parent, "Equaliser")
for i = 0, 25 do
	local bar = Kit.make("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 10 + i * 31.4, 1, -10),
		Size = UDim2.new(0, 23, 0.2 + 0.5 * math.abs(math.sin(i * 0.55)), 0),
		BackgroundColor3 = roblox.Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		LayoutOrder = i,
	}, bars)
	Kit.make("UIGradient", {
		Rotation = 90,
		Color = roblox.ColorSequence.new(CYAN, PINK),
	}, bar)
end
for _, side in { -1, 1 } do
	local glow = if side > 0 then PINK else CYAN
	drum(
		"Turntable",
		0.85,
		0.14,
		(booth * CFrame.new(side * 2.6, 3.87, -0.1)).Position,
		hex("#0b0b12"),
		PLASTIC
	)
	drum("TurntableGlow", 0.3, 0.16, (booth * CFrame.new(side * 2.6, 3.9, -0.1)).Position, glow, NEON)
	local speaker = booth * CFrame.new(side * 7.7, 0, 0.2)
	block("Speaker", Vector3.new(2.7, 6.2, 2.2), speaker * CFrame.new(0, 3.1, 0), hex("#15141f"), PLASTIC)
	mesh("SpeakerCones", speaker * CFrame.new(0, 0, -1.12), hex("#08080c"), PLASTIC)
	mesh("SpeakerRings", speaker * CFrame.new(0, 0, -1.11), glow, NEON):SetAttribute("HR_Ambient", "Breathe")
end
block("Mixer", Vector3.new(1.3, 0.3, 0.9), booth * CFrame.new(0, 3.85, -0.2), hex("#0b0b12"), PLASTIC)
-- Where the DJ stands (DealerService).
room.marker("DjSpot", CFrame.new(0, 1.9, 31.4), Vector3.new(2, 0.2, 2))

-- Pergola and the neon sign.
for _, side in { -1, 1 } do
	for _, z in { 27.2, 32.6 } do
		block("PergolaPost", Vector3.new(0.5, 15, 0.5), CFrame.new(side * 12.5, 7.6, z), INK, METAL)
	end
end
for _, z in { 27.2, 32.6 } do
	block("PergolaBeam", Vector3.new(26.4, 0.5, 0.6), CFrame.new(0, 15, z), INK, METAL)
end
for i = -11, 11, 2 do
	block("PergolaSlat", Vector3.new(0.3, 0.35, 6.6), CFrame.new(i, 15.35, 29.9), INK, METAL)
end
local sign = room.screen(
	"NeonSign",
	Vector3.new(20.6, 3.6, 0.2),
	CFrame.new(0, 10.9, 27.4),
	Vector2.new(1236, 216),
	2,
	hex("#0c0915")
)
local letters =
	room.text(sign, "HIGH ROLLERS", hex("#ffe6f1"), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.92, 0.72))
Kit.make("UIStroke", { Color = PINK, Thickness = 7 }, letters)
room.lamp("SignLight", "PointLight", Vector3.new(0, 11, 24.4), { Color = PINK, Brightness = 0.9, Range = 24 })

---------------------------------------------------------------- string lights
for _, p in { { -13.6, 14, -16 }, { -13.6, 14.5, 8 }, { 14.5, 14.5, 8 }, { 26, 14, -14 }, { 27.5, 14, 16 } } do
	drum("LightPole", 0.13, p[2], Vector3.new(p[1], p[2], p[3]), hex("#5e483c"), METAL)
	ball("PoleTop", 0.24, Vector3.new(p[1], p[2], p[3]), COPPER, METAL)
end
mesh("StringWire", HOME, hex("#15151c"), PLASTIC)
mesh("StringCaps", HOME, hex("#15151c"), PLASTIC)
mesh("StringBulbs", HOME, hex("#e09c78"), NEON):SetAttribute("HR_Ambient", "Breathe")
for _, p in { { -6, 12, 6 }, { 7, 12, 5 }, { 0, 12.5, 15 }, { 18, 12, 0 } } do
	room.lamp("StringLight", "PointLight", Vector3.new(p[1], p[2], p[3]), {
		Color = AMBER,
		Brightness = 0.5,
		Range = 24,
	})
end

---------------------------------------------------------------- palms
for i, spec in
	{ { -12.6, 22, 1, 200 }, { 25.5, 12.5, 1.05, 100 }, { 25.6, -10, 0.9, 20 }, { 14.6, 29.5, 1.1, 60 } }
do
	local at = CFrame.new(spec[1], FLOOR_Y, spec[2])
	local crown = at * CFrame.new(0, 1.9, 0) * yaw(spec[4])
	mesh("PalmPot", at, hex("#8d8792"), PLASTIC, Decor, { shadow = true })
	mesh("PalmTrunk", crown, hex("#54402f"), Enum.Material.Wood, Decor, { scale = spec[3] })
	mesh("PalmLeaves", crown, hex("#2f8a4c"), PLASTIC, Decor, { scale = spec[3], doubleSided = true })
	room.lamp("PalmLight", "PointLight", Vector3.new(spec[1], 3.6, spec[2] - 2), {
		Color = if i == 1 then CYAN else PINK,
		Brightness = 0.4,
		Range = 13,
	})
end

---------------------------------------------------------------- city
local city = room.folder("City", Decor)
mesh("RoofCityNear", HOME, hex("#14152a"), PLASTIC, city)
mesh("RoofCityMid", HOME, hex("#1c1834"), PLASTIC, city)
mesh("RoofCityFar", HOME, hex("#2c1c40"), PLASTIC, city)
mesh("RoofCityWarmA", HOME, hex("#c79458"), NEON, city)
mesh("RoofCityWarmB", HOME, hex("#a87844"), NEON, city)
mesh("RoofCityCool", HOME, hex("#8098b8"), NEON, city)
mesh("RoofCityPink", HOME, hex("#a85c88"), NEON, city)
mesh("RoofCrownPink", HOME, hex("#ff6fb0"), NEON, city)
mesh("RoofCrownCyan", HOME, hex("#5fd8ea"), NEON, city)

-- Two helicopters on slow rounds; the near one sweeps a searchlight.
for i, spec in
	{
		{ x = 10, y = 27, z = 70, radius = 46, speed = 0.13, scale = 1.5, beam = true },
		{ x = -40, y = 46, z = 190, radius = 90, speed = -0.09, scale = 1.9, beam = false },
	}
do
	local heli = Kit.make("Model", { Name = "Helicopter" }, city)
	local at = CFrame.new(spec.x, spec.y, spec.z)
	local opts = { scale = spec.scale }
	local body = mesh("HeliBody", at, hex("#23263a"), METAL, heli, opts)
	mesh("HeliGlass", at, hex("#0b0d16"), GLASS, heli, opts)
	mesh("HeliGlow", at, PINK, NEON, heli, opts)
	mesh("HeliRotor", at * CFrame.new(0, 2.05 * spec.scale, 0), hex("#23263a"), METAL, heli, opts)
	heli.PrimaryPart = body
	for _, light in { { -1.45, 0, 0, "#ff3030" }, { 1.45, 0, 0, "#40ff70" }, { 0, 1.9, 6.3, "#ffffff" } } do
		ball(
			"Beacon",
			0.16 * spec.scale,
			(at * CFrame.new(Vector3.new(light[1], light[2], light[3]) * spec.scale)).Position,
			hex(light[4]),
			NEON,
			heli
		):SetAttribute("HR_Ambient", "Blink")
	end
	if spec.beam then
		local from = Kit.make("Attachment", { Name = "BeamFrom", Position = Vector3.new(0, -1.8, 0) }, body)
		local to = Kit.make("Attachment", { Name = "BeamTo", Position = Vector3.new(8, -48, 0) }, body)
		Kit.make("Beam", {
			Name = "Searchlight",
			Attachment0 = from,
			Attachment1 = to,
			Width0 = 0.8,
			Width1 = 15,
			FaceCamera = true,
			LightEmission = 1,
			LightInfluence = 0,
			Color = roblox.ColorSequence.new(hex("#cfe4ff")),
			Transparency = Kit.curve({ { 0, 0.6 }, { 1, 1 } }),
			Segments = 1,
		}, body)
	end
	room.motion(heli, "Circle", { Radius = spec.radius, Speed = spec.speed, Phase = i * 2.1, Bank = 9 })
end

---------------------------------------------------------------- lights
room.lamp("TableKey", "SpotLight", Vector3.new(0, FLOOR_Y + 16, -3), {
	Color = hex("#ffdcb8"),
	Brightness = 0.6,
	Range = 38,
	Angle = 95,
	Face = Enum.NormalId.Bottom,
	Shadows = true,
}):SetAttribute("HR_Ambient", "Key")
room.lamp(
	"FrontLight",
	"PointLight",
	Vector3.new(4, 10, -16),
	{ Color = hex("#ff9ad0"), Brightness = 0.45, Range = 26 }
)
room.lamp("ConsoleLight", "PointLight", Vector3.new(0, FLOOR_Y + 5.6, 13.2), {
	Color = PINK,
	Brightness = 0.4,
	Range = 10,
})
room.lamp(
	"DjLight",
	"PointLight",
	Vector3.new(0, 7.6, 28.6),
	{ Color = hex("#ffb0d8"), Brightness = 0.9, Range = 9 }
)

room.camera(Vector3.new(4.8, 13, -21), Vector3.new(-0.4, 5, 5))
room.save(Vector3.new(-8, FLOOR_Y + 0.1, -22), {
	"StringWire",
	"StringCaps",
	"PoolLight",
	"RoofCityPink",
	"RoofCityCool",
	"PalmLeaves",
	"FireStones",
	"Sparks",
	"SpeakerCones",
	"Helicopter",
	"Searchlight",
	"PergolaSlat",
})
