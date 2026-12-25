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

	-- Sunset at sea. The sun sits low over the stern, a little to the right of the dealer.
	Yacht = {
		lighting = {
			ClockTime = 17,
			GeographicLatitude = 90,
			Brightness = 2.6,
			Ambient = Color3.fromRGB(104, 84, 92),
			OutdoorAmbient = Color3.fromRGB(142, 112, 118),
			ColorShift_Top = Color3.fromRGB(255, 168, 104),
			EnvironmentDiffuseScale = 0.7,
			EnvironmentSpecularScale = 0.8,
			ShadowSoftness = 0.35,
		},
		atmosphere = {
			Density = 0.3,
			Offset = 0.1,
			Haze = 1.9,
			Glare = 0.35,
			Color = Color3.fromRGB(255, 186, 140),
			Decay = Color3.fromRGB(214, 104, 112),
		},
		bloom = { Intensity = 0.5, Size = 28, Threshold = 1.7 },
		sunRays = { Enabled = true, Intensity = 0.09, Spread = 0.6 },
		grade = { Contrast = 0.06, Saturation = 0.12, TintColor = Color3.fromRGB(255, 244, 234) },
		sky = { SunAngularSize = 15, StarCount = 0, CelestialBodiesShown = true },
		clouds = { Cover = 0.52, Density = 0.35, Color = Color3.fromRGB(255, 190, 168) },
		water = {
			properties = {
				WaterColor = Color3.fromRGB(22, 118, 126),
				WaterReflectance = 0.7,
				WaterTransparency = 0.25,
				WaterWaveSize = 0.32,
				WaterWaveSpeed = 13,
			},
			boxes = {
				{ cframe = CFrame.new(0, -13, 640), size = Vector3.new(2000, 8, 1520) },
			},
		},
	},

	-- Night, high up in a storm. The cabin's own lamps light it.
	SkyJet = {
		lighting = {
			ClockTime = 0,
			Ambient = Color3.fromRGB(92, 84, 84),
			OutdoorAmbient = Color3.fromRGB(46, 58, 92),
			EnvironmentDiffuseScale = 0.3,
		},
		atmosphere = {
			Density = 0.46,
			Haze = 2.6,
			Color = Color3.fromRGB(72, 88, 134),
			Decay = Color3.fromRGB(26, 34, 64),
		},
		bloom = { Intensity = 0.45, Size = 22, Threshold = 1.5 },
		sky = { StarCount = 400, CelestialBodiesShown = false },
	},

	-- A party above the city at midnight.
	Rooftop = {
		lighting = {
			ClockTime = 0,
			Ambient = Color3.fromRGB(84, 62, 104),
			OutdoorAmbient = Color3.fromRGB(64, 42, 88),
			EnvironmentDiffuseScale = 0.35,
			EnvironmentSpecularScale = 0.8,
		},
		atmosphere = {
			Density = 0.3,
			Haze = 1.6,
			Color = Color3.fromRGB(126, 62, 138),
			Decay = Color3.fromRGB(72, 26, 92),
		},
		bloom = { Intensity = 0.6, Size = 26, Threshold = 1.35 },
		grade = { Contrast = 0.08, Saturation = 0.12 },
		sky = { StarCount = 3000, CelestialBodiesShown = false },
	},
}

return table.freeze({ base = BASE, byId = Looks })
