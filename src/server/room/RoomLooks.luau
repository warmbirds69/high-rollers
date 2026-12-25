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
			Brightness = 2,
			Ambient = Color3.fromRGB(70, 54, 66),
			OutdoorAmbient = Color3.fromRGB(142, 112, 118),
			ColorShift_Top = Color3.fromRGB(90, 45, 20),
			EnvironmentDiffuseScale = 0.25,
			EnvironmentSpecularScale = 0.8,
			ShadowSoftness = 0.35,
			ExposureCompensation = -0.2,
		},
		atmosphere = {
			Density = 0.3,
			Offset = 0.1,
			Haze = 2.1,
			Glare = 0.35,
			Color = Color3.fromRGB(255, 186, 150),
			Decay = Color3.fromRGB(236, 100, 122),
		},
		bloom = { Intensity = 0.35, Size = 28, Threshold = 2.2 },
		sunRays = { Enabled = true, Intensity = 0.09, Spread = 0.6 },
		grade = { Contrast = 0.06, Saturation = 0.12, TintColor = Color3.fromRGB(255, 244, 234) },
		sky = { SunAngularSize = 11, StarCount = 0, CelestialBodiesShown = true },
		clouds = { Cover = 0.52, Density = 0.35, Color = Color3.fromRGB(255, 190, 168) },
		water = {
			properties = {
				WaterColor = Color3.fromRGB(14, 110, 122),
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
			Ambient = Color3.fromRGB(44, 38, 40),
			OutdoorAmbient = Color3.fromRGB(70, 86, 128),
			EnvironmentDiffuseScale = 0.15,
			EnvironmentSpecularScale = 0.5,
		},
		atmosphere = {
			Density = 0.3,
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
			Ambient = Color3.fromRGB(36, 25, 47),
			OutdoorAmbient = Color3.fromRGB(150, 76, 155),
			EnvironmentDiffuseScale = 0.12,
			EnvironmentSpecularScale = 0.5,
		},
		atmosphere = {
			Density = 0.35,
			Haze = 2.6,
			Color = Color3.fromRGB(230, 100, 185),
			Decay = Color3.fromRGB(165, 50, 150),
		},
		bloom = { Intensity = 0.4, Size = 20, Threshold = 2.2 },
		grade = { Contrast = 0.06, Saturation = 0 },
		sky = { StarCount = 3000, CelestialBodiesShown = false },
	},
}

return table.freeze({ base = BASE, byId = Looks })
