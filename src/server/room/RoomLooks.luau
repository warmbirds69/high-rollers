--!strict
-- How each room is lit: the Lighting properties, effects, sky and water that go with a map
-- but can't live inside its Model. MapLoader.applyLook puts one on.
-- A property left out of a room falls back to BASE, so changing rooms never leaves a value behind.

export type Look = {
	lighting: { [string]: any }?,
	atmosphere: { [string]: any }?,
	bloom: { [string]: any }?,
	sunRays: { [string]: any }?,
	grade: { [string]: any }?,
	sky: { [string]: any }?, -- a Sky with these properties (nil = none)
	clouds: { [string]: any }?, -- Clouds in the Terrain (nil = none)
	water: { [string]: any }?, -- Terrain water properties, { properties, boxes = { { cframe, size } } }
}

-- The Gold Room, which is what room.project.json starts with.
local BASE = {
	lighting = {
		ClockTime = 0,
		GeographicLatitude = 0,
		Brightness = 0,
		Ambient = Color3.new(0.306, 0.275, 0.329),
		OutdoorAmbient = Color3.new(0.118, 0.11, 0.133),
		ColorShift_Top = Color3.new(0, 0, 0),
		EnvironmentDiffuseScale = 0.35,
		EnvironmentSpecularScale = 0.6,
		GlobalShadows = true,
		ShadowSoftness = 0.2,
		ExposureCompensation = 0,
	},
	atmosphere = {
		Density = 0,
		Offset = 0,
		Haze = 0,
		Glare = 0,
		Color = Color3.fromRGB(199, 199, 199),
		Decay = Color3.fromRGB(106, 112, 125),
	},
	bloom = { Enabled = true, Intensity = 0.35, Size = 20, Threshold = 1.6 },
	sunRays = { Enabled = false, Intensity = 0.05, Spread = 0.3 },
	grade = {
		Enabled = true,
		Brightness = 0,
		Contrast = 0.03,
		Saturation = 0,
		TintColor = Color3.new(1, 1, 1),
	},
}

local Looks: { [string]: Look } = {
	GoldRoom = {},
}

return table.freeze({ base = BASE, byId = Looks })
