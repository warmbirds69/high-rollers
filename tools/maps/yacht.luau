--!nonstrict
-- Builds assets/maps/Yacht.rbxm: the bow deck of a white yacht at sunset, the city on the horizon.
-- Run from the repo root:  lune run tools/maps/yacht
-- The sea, sun and sky are in src/server/room/RoomLooks.luau.

local roblox = require("@lune/roblox")
local Kit = require("./kit")

local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum
local hex, yaw = Kit.hex, Kit.yaw
local PLASTIC, METAL, NEON = Enum.Material.SmoothPlastic, Enum.Material.Metal, Enum.Material.Neon
local WOOD, GLASS, CARPET = Enum.Material.Wood, Enum.Material.Glass, Enum.Material.Carpet
local FABRIC, MARBLE = Enum.Material.Fabric, Enum.Material.Marble
local FLOOR_Y = Kit.FLOOR_Y

local room = Kit.new("Yacht")
local mesh, block, drum, ball = room.mesh, room.block, room.drum, room.ball
local Decor, Structure = room.Decor, room.Structure

local WHITE, GOLD, TEAL = hex("#f4efe9"), hex("#d9a850"), hex("#0f8a86")
local CORAL, CREAM, GLOW = hex("#ff8a66"), hex("#f6ede0"), hex("#ffd9a0")
local HOME = CFrame.new()

local t = {
	felt = hex("#077277"),
	line = hex("#e9c46f"),
	lineMaterial = PLASTIC,
	rail = hex("#f3ebe0"),
	trim = GOLD,
	apron = WHITE,
	apronMaterial = PLASTIC,
	drum = hex("#f0e6d8"),
	drumMaterial = MARBLE,
	tray = WHITE,
	chips = { TEAL, hex("#ff7a55"), hex("#fffaf0") },
	stone = hex("#f0e6d8"),
	stoneMaterial = MARBLE,
	glow = GLOW,
	hide = hex("#f6efe6"),
	soft = hex("#f0d9c4"),
	hostHide = hex("#f6efe6"),
	hostSoft = CORAL,
	sofa = hex("#f4e9dc"),
	sofaBack = hex("#fbf3e8"),
	sofaBase = WHITE,
	drinks = { hex("#ff9a4a"), hex("#ff6f7d"), hex("#35c4b5") },
}
room.table(t)
room.chairs(t)
room.sofas(t, 0.93)
room.dealer(t, true)

---------------------------------------------------------------- the boat
mesh("YachtDeck", HOME, hex("#a8693f"), WOOD, Structure)
mesh("YachtSeams", HOME, hex("#3d2314"), PLASTIC, Decor)
mesh("YachtHull", HOME, WHITE, PLASTIC, Structure, { reflectance = 0.04 })
mesh("YachtBulwark", HOME, WHITE, PLASTIC, Structure, { shadow = true })
mesh("YachtGlow", HOME, GLOW, NEON)
mesh("YachtRail", HOME, GOLD, METAL)
mesh("YachtGlass", HOME, hex("#ffe2d4"), GLASS, Structure, { transparency = 0.86 })
room.disc("RugEdge", 15.3, 0.05, FLOOR_Y + 0.05, GOLD, METAL, Decor)
room.disc("Rug", 15.05, 0.1, FLOOR_Y + 0.08, hex("#efe4d6"), CARPET, Structure)
room.disc("RugBand", 14.1, 0.02, FLOOR_Y + 0.1, TEAL, CARPET, Decor)
room.disc("RugCentre", 13.6, 0.02, FLOOR_Y + 0.12, hex("#efe4d6"), CARPET, Decor)

-- The house flag at the bow.
local mast = CFrame.new(0, FLOOR_Y, 38.5)
mesh("FlagMast", mast, WHITE, PLASTIC)
mesh("FlagBall", mast, GOLD, METAL)
local flag = room.folder("Flag", Decor)
mesh("FlagWhite", mast, hex("#fffaf2"), FABRIC, flag)
mesh("FlagBand", mast, TEAL, FABRIC, flag)
room.emblem("EmblemAnchor", mast * CFrame.new(2.7, 11.4, -0.42) * yaw(14), 0.95, GOLD, METAL, flag)

---------------------------------------------------------------- on deck
local function lounger(x, z, turn, pillow)
	local at = CFrame.new(x, FLOOR_Y, z) * CFrame.Angles(0, turn, 0)
	mesh("LoungerFrame", at, WHITE, PLASTIC, Decor, { shadow = true })
	mesh("LoungerPad", at, hex("#fff6ea"), FABRIC)
	mesh("LoungerPillow", at, pillow, FABRIC)
	mesh("LoungerLegs", at, GOLD, METAL)
end
lounger(18.1, -9, 0.25, CORAL)
lounger(18.3, -1.5, 0.12, TEAL)
lounger(-18.2, -12, -0.25, TEAL)

local parasol = CFrame.new(19.4, FLOOR_Y + 8.4, 6.2)
mesh("ParasolBright", parasol, hex("#ff9270"), FABRIC, Decor, { shadow = true, doubleSided = true })
mesh("ParasolLight", parasol, hex("#fff3e4"), FABRIC, Decor, { shadow = true, doubleSided = true })
mesh("ParasolPole", parasol, GOLD, METAL)
drum("ParasolFoot", 0.9, 0.3, Vector3.new(19.4, FLOOR_Y + 0.3, 6.2), WHITE, PLASTIC)

local tub = CFrame.new(-17.6, FLOOR_Y, 1.5)
mesh("TubShell", tub, WHITE, PLASTIC, Decor, { shadow = true })
mesh("TubTrim", tub, GOLD, METAL)
drum("TubWater", 3.1, 0.1, Vector3.new(-17.6, FLOOR_Y + 1.62, 1.5), hex("#3fd6cc"), GLASS).Transparency = 0.2
drum("TubGlow", 3.1, 0.1, Vector3.new(-17.6, FLOOR_Y + 1.4, 1.5), hex("#1c9f9a"), NEON)
local steam = room.marker("TubSteam", CFrame.new(-17.6, FLOOR_Y + 1.8, 1.5), Vector3.new(4, 0.1, 4), Decor)
Kit.make("ParticleEmitter", {
	Texture = "rbxasset://textures/particles/smoke_main.dds",
	Color = roblox.ColorSequence.new(hex("#ffe9dc")),
	Size = Kit.curve({ { 0, 0.6 }, { 1, 2.2 } }),
	Transparency = Kit.curve({ { 0, 1 }, { 0.3, 0.88 }, { 1, 1 } }),
	Lifetime = roblox.NumberRange.new(2.5, 4),
	Speed = roblox.NumberRange.new(0.5, 1),
	Rate = 6,
	LightInfluence = 1,
}, steam)
room.lamp("TubLight", "PointLight", Vector3.new(-17.6, 3.6, 1.5), {
	Color = hex("#5ff0e4"),
	Brightness = 0.9,
	Range = 10,
})

for _, at in { { 15.2, -15 }, { -14.8, -6.5 }, { 15.6, 11.5 }, { -15.6, 11.5 } } do
	local foot = Vector3.new(at[1], FLOOR_Y, at[2])
	mesh("LanternFrame", CFrame.new(foot), GOLD, METAL)
	drum("Candle", 0.28, 0.9, foot + Vector3.new(0, 1.05, 0), CREAM, PLASTIC)
	ball("CandleFlame", 0.16, foot + Vector3.new(0, 1.2, 0), hex("#ffb84f"), NEON):SetAttribute(
		"HR_Ambient",
		"Candle"
	)
	room.lamp("LanternLight", "PointLight", foot + Vector3.new(0, 1.6, 0), {
		Color = hex("#ffb260"),
		Brightness = 1.6,
		Range = 11,
	})
end

---------------------------------------------------------------- out at sea
local sea = room.folder("Sea", Decor)
mesh("HorizonTowers", HOME, hex("#8a4a4c"), PLASTIC, sea)
mesh("HorizonWarm", HOME, hex("#ffd58a"), NEON, sea)
mesh("HorizonCool", HOME, hex("#e8dcff"), NEON, sea)
for i, spec in { { -150, 330, 1, 0.5 }, { 95, 240, 0.8, -0.7 } } do
	local boat = Kit.make("Model", { Name = "SailBoat" }, sea)
	local at = CFrame.new(spec[1], -9, spec[2]) * CFrame.Angles(0, spec[4], 0)
	local hull = mesh("BoatHull", at, WHITE, PLASTIC, boat, { scale = spec[3] })
	mesh("BoatSail", at, hex("#fff0dc"), FABRIC, boat, { scale = spec[3], doubleSided = true })
	boat.PrimaryPart = hull
	room.motion(boat, "Bob", { Roll = 3, Lift = 0.35, Every = 5 + i })
end
for i, spec in { { -30, 34, 120, 1 }, { -24, 37, 126, 0.8 }, { -40, 31, 130, 0.9 }, { 52, 40, 150, 1 } } do
	local gull =
		mesh("Gull", CFrame.new(spec[1], spec[2], spec[3]), hex("#4a3040"), PLASTIC, sea, { scale = spec[4] * 1.7 })
	room.motion(gull, "Circle", { Radius = 22 + i * 4, Speed = 0.09 + i * 0.012, Phase = i * 0.5 })
end

---------------------------------------------------------------- lights
-- The low sun does most of it; these lift the faces and the felt.
room.lamp("TableKey", "SpotLight", Vector3.new(0, FLOOR_Y + 15, -5), {
	Color = hex("#ffe6d2"),
	Brightness = 1.5,
	Range = 36,
	Angle = 100,
	Face = Enum.NormalId.Bottom,
}):SetAttribute("HR_Ambient", "Key")
room.lamp("FaceLight", "PointLight", Vector3.new(0, FLOOR_Y + 8, -3), {
	Color = hex("#ffdcc4"),
	Brightness = 0.9,
	Range = 24,
})
room.lamp("ConsoleLight", "PointLight", Vector3.new(0, FLOOR_Y + 5.6, 13.2), {
	Color = GLOW,
	Brightness = 0.7,
	Range = 10,
})

room.camera(Vector3.new(5.6, 13, -21), Vector3.new(-1, 4.6, 5))
room.save(Vector3.new(-14, FLOOR_Y + 0.1, -22), {
	"YachtSeams",
	"LanternFrame",
	"Candle",
	"CandleFlame",
	"Gull",
	"SailBoat",
	"HorizonCool",
	"TubTrim",
	"LoungerLegs",
	"EmblemAnchor",
})
