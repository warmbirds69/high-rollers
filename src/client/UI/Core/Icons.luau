--!strict
-- Icon atlas lookup. Icons are white glyphs in one uploaded image, tinted with ImageColor3.
-- Source: Lucide icons (ISC licence), rendered by tools/build-icon-atlas.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Assets = require(ReplicatedStorage.Shared.Config.Assets)

local Icons = {}

Icons.CellSize = Vector2.new(64, 64)

local RECTS: { [string]: Vector2 } = {
	["menu"] = Vector2.new(0, 0),
	["mic"] = Vector2.new(64, 0),
	["mic-off"] = Vector2.new(128, 0),
	["users"] = Vector2.new(192, 0),
	["crown"] = Vector2.new(256, 0),
	["shield"] = Vector2.new(320, 0),
	["search"] = Vector2.new(384, 0),
	["x"] = Vector2.new(448, 0),
	["chevron-down"] = Vector2.new(0, 64),
	["chevron-right"] = Vector2.new(64, 64),
	["arrow-left"] = Vector2.new(128, 64),
	["check"] = Vector2.new(192, 64),
	["settings"] = Vector2.new(256, 64),
	["layout-grid"] = Vector2.new(320, 64),
	["bell"] = Vector2.new(384, 64),
	["info"] = Vector2.new(448, 64),
	["triangle-alert"] = Vector2.new(0, 128),
	["circle-check"] = Vector2.new(64, 128),
	["loader-circle"] = Vector2.new(128, 128),
	["lock"] = Vector2.new(192, 128),
	["door-open"] = Vector2.new(256, 128),
	["message-circle"] = Vector2.new(320, 128),
	["server"] = Vector2.new(384, 128),
	["plus"] = Vector2.new(448, 128),
	["user"] = Vector2.new(0, 192),
	["star"] = Vector2.new(64, 192),
	["smile"] = Vector2.new(128, 192),
	["hand"] = Vector2.new(192, 192),
	["armchair"] = Vector2.new(256, 192),
	["volume-2"] = Vector2.new(320, 192),
	["eye"] = Vector2.new(384, 192),
	["sparkles"] = Vector2.new(448, 192),
}

export type IconName = string

-- Full-colour art in Assets.HudIcons. `glyph` is the white icon shown until that image
-- is uploaded; card art has none, PlayingCard draws its own fallback.
type Art = { offset: Vector2, size: Vector2, glyph: string? }
local ART: { [string]: Art } = {
	["servers"] = { offset = Vector2.new(0, 0), size = Vector2.new(128, 128), glyph = "server" },
	["chat"] = { offset = Vector2.new(128, 0), size = Vector2.new(128, 128), glyph = "message-circle" },
	["players"] = { offset = Vector2.new(256, 0), size = Vector2.new(128, 128), glyph = "users" },
	["settings"] = { offset = Vector2.new(384, 0), size = Vector2.new(128, 128), glyph = "settings" },
	["shop"] = { offset = Vector2.new(512, 0), size = Vector2.new(128, 128), glyph = "star" },
	["create"] = { offset = Vector2.new(640, 0), size = Vector2.new(128, 128), glyph = "plus" },
	["key"] = { offset = Vector2.new(768, 0), size = Vector2.new(128, 128), glyph = "lock" },
	["cards"] = { offset = Vector2.new(896, 0), size = Vector2.new(128, 128), glyph = "star" },
	["crown"] = { offset = Vector2.new(0, 128), size = Vector2.new(128, 128), glyph = "crown" },
	["chip"] = { offset = Vector2.new(128, 128), size = Vector2.new(128, 128), glyph = "star" },
	["credits"] = { offset = Vector2.new(256, 128), size = Vector2.new(128, 128), glyph = "star" },
	["leave"] = { offset = Vector2.new(384, 128), size = Vector2.new(128, 128), glyph = "door-open" },
	["seat"] = { offset = Vector2.new(512, 128), size = Vector2.new(128, 128), glyph = "armchair" },
	["smile"] = { offset = Vector2.new(640, 128), size = Vector2.new(128, 128), glyph = "smile" },
	["hand"] = { offset = Vector2.new(768, 128), size = Vector2.new(128, 128), glyph = "hand" },
	["star"] = { offset = Vector2.new(896, 128), size = Vector2.new(128, 128), glyph = "star" },
	["sick"] = { offset = Vector2.new(0, 256), size = Vector2.new(128, 128), glyph = "triangle-alert" },
	["vault"] = { offset = Vector2.new(128, 256), size = Vector2.new(128, 128), glyph = "sparkles" },
	["close"] = { offset = Vector2.new(256, 256), size = Vector2.new(128, 128), glyph = "x" },
	["grid"] = { offset = Vector2.new(384, 256), size = Vector2.new(128, 128), glyph = "layout-grid" },
	["drink"] = { offset = Vector2.new(512, 256), size = Vector2.new(128, 128), glyph = "star" },
	["nametag"] = { offset = Vector2.new(640, 256), size = Vector2.new(128, 128), glyph = "user" },
	["aura"] = { offset = Vector2.new(768, 256), size = Vector2.new(128, 128), glyph = "sparkles" },
	["spade"] = { offset = Vector2.new(0, 384), size = Vector2.new(128, 128) },
	["heart"] = { offset = Vector2.new(128, 384), size = Vector2.new(128, 128) },
	["diamond"] = { offset = Vector2.new(256, 384), size = Vector2.new(128, 128) },
	["club"] = { offset = Vector2.new(384, 384), size = Vector2.new(128, 128) },
	["jack"] = { offset = Vector2.new(0, 512), size = Vector2.new(256, 332) },
	["queen"] = { offset = Vector2.new(256, 512), size = Vector2.new(256, 332) },
	["king"] = { offset = Vector2.new(512, 512), size = Vector2.new(256, 332) },
	["joker"] = { offset = Vector2.new(768, 512), size = Vector2.new(256, 332) },
}

function Icons.hasArt(): boolean
	return Assets.HudIcons ~= 0
end

-- Applies full-colour art, or its white glyph while the art isn't uploaded.
function Icons.applyArt(image: ImageLabel | ImageButton, name: string)
	local art = ART[name]
	assert(art, `unknown art {name}`)
	if Assets.HudIcons == 0 then
		assert(art.glyph, `art {name} needs Assets.HudIcons`)
		Icons.apply(image, art.glyph)
		return
	end
	local target = image :: any
	target.Image = `rbxassetid://{Assets.HudIcons}`
	target.ImageRectOffset = art.offset
	target.ImageRectSize = art.size
	target.ImageColor3 = Color3.new(1, 1, 1)
	target.ScaleType = Enum.ScaleType.Fit
end

function Icons.isAtlasUploaded(): boolean
	return Assets.IconAtlas ~= 0
end

function Icons.has(name: string): boolean
	return if RECTS[name] then true else false
end

-- Applies an icon to an ImageLabel or ImageButton.
function Icons.apply(image: ImageLabel | ImageButton, name: string)
	local offset = RECTS[name]
	assert(offset, `unknown icon {name}`)
	local target = image :: any -- ImageLabel and ImageButton share these properties
	target.Image = if Assets.IconAtlas ~= 0 then `rbxassetid://{Assets.IconAtlas}` else ""
	target.ImageRectOffset = offset
	target.ImageRectSize = Icons.CellSize
	target.ScaleType = Enum.ScaleType.Fit
end

return Icons
