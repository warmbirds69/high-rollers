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
