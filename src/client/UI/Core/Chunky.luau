--!strict
-- The chunky HUD look: a thick near-black outline, a bright inner rim, and a stepped
-- fill (gloss on top, a darker lip along the bottom) so tiles and buttons look moulded.
-- Components add these pieces instead of drawing their own borders:
--   local rim = Chunky.dress(frame, Theme.Color.Gold)
--   Chunky.ink(label)  -- outlined lettering

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Create)

local Chunky = {}

local function grey(v: number): Color3
	return Color3.new(v, v, v)
end

-- Multiplied into BackgroundColor3, so one gradient suits every fill colour and hover
-- tweens keep working.
local BEVEL = ColorSequence.new({
	ColorSequenceKeypoint.new(0, grey(1)),
	ColorSequenceKeypoint.new(0.46, grey(0.95)),
	ColorSequenceKeypoint.new(0.48, grey(0.87)),
	ColorSequenceKeypoint.new(0.86, grey(0.8)),
	ColorSequenceKeypoint.new(0.87, grey(0.55)),
	ColorSequenceKeypoint.new(1, grey(0.5)),
})
local GRADE = ColorSequence.new(grey(1), grey(0.72))

function Chunky.outline(thickness: number?): UIStroke
	return Create("UIStroke", {
		Name = "Outline",
		Color = Theme.Color.Outline,
		Thickness = thickness or Theme.Size.OutlineWidth,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Outer,
	})
end

function Chunky.rim(color: Color3?, transparency: number?, thickness: number?): UIStroke
	return Create("UIStroke", {
		Name = "Rim",
		Color = color or Theme.Color.Rim,
		Thickness = thickness or Theme.Size.RimWidth,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Inner,
		ZIndex = 2,
	})
end

-- For buttons and tiles: gloss line and bottom lip.
function Chunky.bevel(): UIGradient
	return Create("UIGradient", { Name = "Bevel", Color = BEVEL, Rotation = 90 })
end

-- For larger surfaces: a plain top-to-bottom shade.
function Chunky.grade(): UIGradient
	return Create("UIGradient", { Name = "Grade", Color = GRADE, Rotation = 90 })
end

-- Outline, rim and fill shading in one go. Returns the rim, which callers recolour to
-- show state. `flat` uses the plain shade instead of the bevel.
function Chunky.dress(object: GuiObject, rimColor: Color3?, flat: boolean?): UIStroke
	local rim = Chunky.rim(rimColor)
	Chunky.outline().Parent = object
	rim.Parent = object;
	(if flat then Chunky.grade() else Chunky.bevel()).Parent = object
	return rim
end

-- Dark outline around lettering (pass nil to put it in a Children list yourself). Fade it together with TextTransparency.
function Chunky.ink(label: (TextLabel | TextButton)?, thickness: number?): UIStroke
	return Create("UIStroke", {
		Name = "Ink",
		Color = Theme.Color.Outline,
		Thickness = thickness or 1.5,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
		Parent = label,
	})
end

return Chunky
