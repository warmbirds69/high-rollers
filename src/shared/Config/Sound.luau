--!strict
-- Every sound level and sound id in one place (ayds 2026-12-24: everything a little
-- quieter). A sound plays at MASTER x its group's level x its own volume, so one number
-- here turns a whole group up or down. Games (Hands Off, Meltdown, ...) take their
-- levels from here too.
--
-- Ids are Roblox's licensed Pro Sound Effects library on the Creator Store (checked
-- 2026-12-24). A sound with several ids picks one at random each time, so repeats don't
-- sound mechanical.

local Sound = {}

Sound.MASTER = 0.7

Sound.LEVELS = {
	music = 0.35, -- the rooms' music (halved 2026-12-25: ayds wants every map quieter)
	ambience = 0.35, -- room tone, thunder, and chips now and then
	cards = 0.8,
	chips = 0.9,
	drinks = 0.8, -- gulps, and glasses on the table
	ui = 0.6, -- clicks, chimes
	games = 0.8, -- game effects that aren't cards or chips
	entrances = 0.25, -- shop entrances: they play for the whole room, so keep them faint
}

-- What each room (Config/Environments id) sounds like: `tone` loops quietly under the music.
-- Music is Creator Store audio from Roblox's licensed partners.
export type Room = { tone: number, toneVolume: number, music: { number }, musicVolume: number }

local JAZZ = {
	134680858099744, -- Late Night Saxophone (DistroKid)
	118638936958413, -- Midnight Chill Jazz (DistroKid)
	88120440731435, -- Sunset Chill Jazz (DistroKid)
}
Sound.ROOMS = {
	GoldRoom = {
		tone = 9112891623, -- Urban Traffic 2: the city below the windows (Pro Sound Effects)
		toneVolume = 0.03, -- never a bar or pub recording: the game shows no alcohol
		music = JAZZ,
		musicVolume = 0.14,
	},
	Yacht = {
		tone = 9112737675, -- Active Water Lap 2 (Pro Sound Effects)
		toneVolume = 0.14,
		music = {
			106045283022083, -- Golden Hour Beach House (DistroKid)
			131731786578196, -- Beach Club Chill Vibes (DistroKid)
			70453269727401, -- Luxury Sunset Piano House (DistroKid)
		},
		musicVolume = 0.11,
	},
	SkyJet = {
		tone = 9112812185, -- Landing Craft Interior 1: a steady hum and hiss (Pro Sound Effects)
		toneVolume = 0.16,
		music = JAZZ,
		musicVolume = 0.12,
	},
	Rooftop = {
		tone = 9112891623, -- Urban Traffic 2, heard from above (Pro Sound Effects)
		toneVolume = 0.07,
		music = {
			128285936198049, -- Ibiza Sunset Deep House 2026 (DistroKid)
			97859324247332, -- Bassline Sunset Drive (DistroKid)
			115400136590784, -- Tropical Summer Night Drive (DistroKid)
		},
		musicVolume = 0.13,
	},
} :: { [string]: Room }

-- `start` skips that many seconds of silence at the head of a recording. When adding a
-- sound, check it with an AudioAnalyzer: several of the library's takes start late, or are
-- many times louder than their neighbours. `gap` is the least time between two of it (a
-- pile of chips landing is a few ticks, not one per chip).
export type Def = {
	group: string,
	ids: { number },
	volume: number,
	speed: NumberRange?,
	start: number?,
	gap: number?,
}

Sound.SOUNDS = {
	-- One card leaving the dealer's hand and landing.
	cardDeal = {
		group = "cards",
		ids = { 9114035590, 9114035710 }, -- Deck Of Cards 6, 9
		volume = 0.35,
		speed = NumberRange.new(0.95, 1.12),
	},
	-- The dealer's riffle shuffle.
	cardShuffle = {
		group = "cards",
		ids = { 9114035348, 9114035979, 9114036134 }, -- Deck Of Cards 2, 13, 16
		volume = 0.45,
		speed = NumberRange.new(0.95, 1.05),
	},
	-- A card dropping into your hand on screen.
	cardHand = {
		group = "cards",
		ids = { 9114035710 },
		volume = 0.2,
		speed = NumberRange.new(1.1, 1.3),
	},
	-- Chips hitting the felt hard (a slam): a sharp clack.
	chipClack = {
		group = "chips",
		ids = { 9114125746, 9114125867, 9114125979 }, -- Dominoes Smack 2, 5, 7
		volume = 0.5,
		speed = NumberRange.new(0.95, 1.1),
	},
	-- A handful of chips landing or settling.
	chipClatter = {
		group = "chips",
		ids = { 9114551884, 9114551970 }, -- Gambling Chips 1, 2
		volume = 0.5,
		speed = NumberRange.new(0.95, 1.08),
	},
	-- One chip dropping onto a stack.
	chipTick = {
		group = "chips",
		ids = { 9114125864 }, -- Dominoes Smack 6: the softest one, as this plays the most
		volume = 0.3,
		speed = NumberRange.new(0.95, 1.15),
		gap = 0.13,
	},
	-- A whole table of drinks slammed down at once.
	drinkThud = {
		group = "drinks",
		ids = { 9117036289 }, -- Mug 6 (full mug on a wood table)
		volume = 1,
		speed = NumberRange.new(0.66, 0.74),
	},
	-- Glass on the table.
	drinkClink = {
		group = "drinks",
		ids = { 9117036289 }, -- Mug 6 (full mug on a wood table)
		volume = 0.5,
		speed = NumberRange.new(0.9, 1.15),
	},
	drinkGulp = {
		group = "drinks",
		ids = { 9114171960, 9114172109, 9114172114 }, -- Drinking Cu Gulping 5, 6, 7
		volume = 0.5,
		start = 0.35,
		speed = NumberRange.new(0.95, 1.1),
	},
	-- After the last of a drink.
	drinkBurp = {
		group = "drinks",
		ids = { 9113414717, 9113414858, 9113414870 }, -- Belch Obnoxious 1, 6, 7
		volume = 0.45,
		speed = NumberRange.new(0.95, 1.2),
	},
	-- Something heavy landing in a table game (two hands on one pile, a bust in Dealer's
	-- Run): a muffled thump, never a blast (ayds 2026-12-24).
	softThump = {
		group = "games",
		ids = { 9113819689 }, -- Cloth Flap 12 (whump, muffled)
		volume = 0.4,
		speed = NumberRange.new(0.76, 0.84),
	},
	-- One low heartbeat while a risky card or spin hangs.
	heartbeat = {
		group = "games",
		ids = { 9113819689 }, -- Cloth Flap 12, slowed to a low thump
		volume = 0.22,
		speed = NumberRange.new(0.55, 0.55),
	},
	-- A low plucked string, for something won (Sfx.win plays two).
	pluck = {
		group = "games",
		ids = { 9120433172 }, -- Violin String Pluck Single Notes 3
		volume = 0.2,
		speed = NumberRange.new(0.5, 0.5), -- an octave down: more upright bass than violin
	},
	-- A pair laid down.
	cardSnap = {
		group = "cards",
		ids = { 9114035710 }, -- Deck Of Cards 9
		volume = 0.3,
		speed = NumberRange.new(0.85, 0.95),
	},
	-- A slice of the Meltdown wheel burning out.
	melt = {
		group = "games",
		ids = { 9119165650 }, -- Sizzle Short And Explosive Sear 4
		volume = 0.1,
		speed = NumberRange.new(0.52, 0.6),
		start = 0.2,
	},
	-- One note of the little jingle for a new profile comment (Sfx.jingle). Soft on purpose.
	commentNote = {
		group = "ui",
		ids = { 9120433172 }, -- Violin String Pluck Single Notes 3
		volume = 0.25,
		speed = NumberRange.new(0.67, 0.67),
	},
	-- Now and then outside the Sky Jet.
	thunder = {
		group = "ambience",
		ids = { 9120015808 }, -- Thunder And Rain 1 (rolling)
		volume = 0.22,
		speed = NumberRange.new(0.8, 0.95),
	},
	-- Shop entrances: the lightning strike, its crackle, and the confetti cannons. Airy
	-- rushes instead of thunder and bangs (ayds 2026-12-24).
	boltWhoosh = {
		group = "entrances",
		ids = { 9119227893, 9119227910 }, -- Slow Whoosh Beefy Airy Pass By 2, 4
		volume = 0.55,
		speed = NumberRange.new(0.95, 1.05),
	},
	electricArc = {
		group = "entrances",
		ids = { 9114236661, 9114237705 }, -- Electric Arcing 4, 6
		volume = 0.3,
		speed = NumberRange.new(1, 1.15),
	},
	spotlightHush = {
		group = "entrances",
		ids = { 9119227893 }, -- Slow Whoosh Beefy Airy Pass By 2
		volume = 0.4,
		speed = NumberRange.new(0.8, 0.85),
	},
	confettiPuff = {
		group = "entrances",
		ids = { 9114374439, 9114374625 }, -- Fast Pass By Airy Whooshes Windy 14, 18
		volume = 0.45,
		speed = NumberRange.new(1.05, 1.15),
	},
} :: { [string]: Def }

-- The level a sound in `group` plays at (MASTER included).
function Sound.level(group: string): number
	return Sound.MASTER * (Sound.LEVELS[group] or 1)
end

return Sound
