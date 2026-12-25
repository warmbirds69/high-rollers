--!strict
-- How each room's cards, chips and dealer light look. The Gold Room is the usual black,
-- purple and gold; the others match their map (Config/Environments). Read with current():
-- it follows the room, so nothing drawn after a map change keeps the old look.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(script.Parent.Parent.Theme)
local Assets = require(script.Parent.Assets)

export type Cards = {
	fill: Color3, -- the face
	shade: Color3, -- multiplies the face towards its bottom edge
	edge: Color3, -- the thick outline, and the sides of the 3D cards
	rim: Color3,
	letters: ColorSequence,
	font: Font,
	suits: { Color3 }, -- ♠ ♥ ♦ ♣, for when there is no art
	back: Color3,
	backShade: Color3?, -- `shade` for the back and other coloured cards, if not the same
	picture: number?, -- a player's own picture on the back (Config/CardDecks)
	art: number, -- the room's own suits, portraits and back (assets/cards); 0 = the HUD icons
}

export type Chip = {
	body: Color3,
	face: Color3,
	insert: Color3, -- the bars and the ring on the face
	tones: { Color3 }?, -- the two colours it drifts between
	mark: Color3?, -- the room's emblem on the top chip (nil = the gold crown)
}

-- Meltdown's reactor (MeltWheel). Never red and black slices: that is a roulette wheel.
export type Wheel = {
	rim: Color3, -- the metal rings
	base: Color3, -- the rail, the gaps and the plate under the pile
	cool: { Color3 }, -- the two colours the slices take in turn
	hot: Color3, -- a melted slice
	spark: Color3,
	trail: Color3, -- what the spark's tail fades to
}

export type RoomTheme = {
	cards: Cards,
	chips: Chip, -- a player's own Table Chips
	matchChips: Chip, -- the chips used inside table games
	wheel: Wheel,
	pad: Color3, -- unlit pads and seat lamps on the table
	dealerKey: Color3, -- the spotlight on the dealer
	dealerRim: Color3, -- the light behind them
	dealerLight: number, -- how strong both are, 1 = as in the Gold Room
}

local function rgb(hex: string): Color3
	return Color3.fromHex(hex)
end

local function suits(dark: Color3, bright: Color3): { Color3 }
	return { dark, bright, bright, dark }
end

local GoldRoom: RoomTheme = {
	cards = {
		fill = Color3.fromRGB(30, 28, 36),
		shade = Color3.new(0.62, 0.62, 0.66),
		edge = Theme.Color.Outline,
		rim = Theme.Color.Gold,
		letters = ColorSequence.new(Theme.Color.GoldSoft, Theme.Color.Gold),
		font = Theme.Font.Title,
		suits = suits(Theme.Color.Gold, Theme.Color.PurpleSoft),
		back = Theme.Color.Purple:Lerp(Theme.Color.PurpleDeep, 0.65), -- table lights brighten it
		art = 0,
	},
	chips = {
		body = Color3.fromRGB(92, 40, 178),
		face = Color3.fromRGB(74, 30, 146),
		insert = Color3.fromRGB(186, 134, 62),
		tones = { Color3.fromRGB(92, 40, 178), Color3.fromRGB(70, 48, 200) },
	},
	matchChips = {
		body = Color3.fromRGB(18, 18, 22),
		face = Color3.fromRGB(26, 25, 32),
		insert = Color3.fromRGB(186, 134, 62),
	},
	wheel = {
		rim = Theme.Color.Gold,
		base = Color3.fromRGB(18, 16, 22),
		cool = { Theme.Color.PurpleDeep, Theme.Color.Purple:Lerp(Theme.Color.PurpleDeep, 0.45) },
		hot = Color3.fromRGB(255, 88, 24),
		spark = Color3.fromRGB(150, 230, 255),
		trail = Theme.Color.PurpleSoft,
	},
	pad = Theme.Color.PurpleDeep,
	dealerKey = Color3.fromRGB(255, 226, 180),
	dealerRim = Color3.fromRGB(150, 90, 255),
	dealerLight = 1,
}

local byId: { [string]: RoomTheme } = {
	GoldRoom = GoldRoom,
	-- White and gold at sunset: cream cards with a sunset back, teal and coral chips.
	Yacht = {
		cards = {
			fill = rgb("#fffaf2"),
			shade = Color3.new(0.97, 0.91, 0.84),
			edge = rgb("#0b3a44"),
			rim = rgb("#dba949"),
			letters = ColorSequence.new(rgb("#128a88"), rgb("#0d6c70")),
			font = Font.fromName("Merriweather", Enum.FontWeight.Bold),
			suits = suits(rgb("#0e8f8c"), rgb("#ff6a4d")),
			back = rgb("#0e8f8c"),
			art = Assets.CardsYacht,
		},
		chips = {
			body = rgb("#f4f1ea"),
			face = rgb("#fbf8f2"),
			insert = rgb("#12928d"),
			tones = { rgb("#f4f1ea"), rgb("#dff3ee") },
			mark = rgb("#0e7f80"),
		},
		matchChips = { body = rgb("#f0683f"), face = rgb("#f27a52"), insert = rgb("#fff6ea") },
		wheel = {
			rim = rgb("#d9a850"),
			base = rgb("#efe6da"),
			cool = { rgb("#0f7f80"), rgb("#4fb3ab") },
			hot = rgb("#ff7440"),
			spark = rgb("#fff1c9"),
			trail = rgb("#ffb27a"),
		},
		pad = rgb("#07565b"),
		dealerKey = rgb("#ffe2c4"),
		dealerRim = rgb("#ffb27a"),
		dealerLight = 0.35,
	},
	-- Cream leather and navy: ivory cards, navy chips, a burgundy set for the games.
	SkyJet = {
		cards = {
			fill = rgb("#fbf4e6"),
			shade = Color3.new(0.93, 0.87, 0.77),
			edge = rgb("#101930"),
			rim = rgb("#c39a55"),
			letters = ColorSequence.new(rgb("#24345f"), rgb("#14203f")),
			font = Font.fromName("Merriweather", Enum.FontWeight.Bold),
			suits = suits(rgb("#14203f"), rgb("#a3243b")),
			back = rgb("#121d3b"),
			art = Assets.CardsSkyJet,
		},
		chips = {
			body = rgb("#1a2a5c"),
			face = rgb("#16254e"),
			insert = rgb("#e8d8b8"),
			tones = { rgb("#1a2a5c"), rgb("#243a7c") },
			mark = rgb("#f0d59b"),
		},
		matchChips = { body = rgb("#efe3cb"), face = rgb("#f4ead6"), insert = rgb("#7a1b2e") },
		wheel = {
			rim = rgb("#c39a55"),
			base = rgb("#e6d8bd"),
			cool = { rgb("#16234d"), rgb("#33498a") },
			hot = rgb("#ffa62e"),
			spark = rgb("#dbe8ff"),
			trail = rgb("#8fb4ff"),
		},
		pad = rgb("#0c1633"),
		dealerKey = rgb("#ffe8cc"),
		dealerRim = rgb("#8fb4ff"),
		dealerLight = 0.5,
	},
	-- A neon party: midnight cards with hot pink and cyan, pink chips.
	Rooftop = {
		cards = {
			fill = rgb("#1c1140"),
			shade = Color3.new(0.55, 0.5, 0.7),
			edge = rgb("#0a0616"),
			rim = rgb("#ff3d94"),
			letters = ColorSequence.new(rgb("#ffffff"), rgb("#ffc4e0")),
			font = Theme.Font.Title,
			suits = suits(rgb("#2fe0f5"), rgb("#ff4fa0")),
			back = rgb("#150b3e"),
			art = Assets.CardsRooftop,
		},
		chips = {
			body = rgb("#e8287a"),
			face = rgb("#a81458"),
			insert = rgb("#f6eef6"),
			tones = { rgb("#e8287a"), rgb("#c22aa8") },
			mark = rgb("#ffffff"),
		},
		matchChips = { body = rgb("#141226"), face = rgb("#1c1936"), insert = rgb("#24cfe6") },
		wheel = {
			rim = rgb("#c48a6a"),
			base = rgb("#150b3e"),
			cool = { rgb("#1d1552"), rgb("#33267f") },
			hot = rgb("#ffc21f"),
			spark = rgb("#c8fbff"),
			trail = rgb("#24cfe6"),
		},
		pad = rgb("#3a0a34"),
		dealerKey = rgb("#ffd9c0"),
		dealerRim = rgb("#ff4fa8"),
		dealerLight = 0.5,
	},
}

local RoomThemes = { byId = table.freeze(byId) }

-- The look of the room this player is in (the Gold Room's in the Lounge).
function RoomThemes.current(): RoomTheme
	local folder = ReplicatedStorage:FindFirstChild("HR_Room")
	local id = folder and folder:GetAttribute("EnvironmentId")
	return if type(id) == "string" and byId[id] then byId[id] else GoldRoom
end

return table.freeze(RoomThemes)
