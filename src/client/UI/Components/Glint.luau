--!nonstrict
-- A band of light that passes over a button now and then, for the few we want people to notice.
-- Reduce Motion: no band.

local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)

local Glint = {}

-- radius: the button's corner radius.
function Glint.new(radius: number): Frame
	local band: UIGradient = Create("UIGradient", {
		Rotation = 25,
		Offset = Vector2.new(-1, 0),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.4, 1),
			NumberSequenceKeypoint.new(0.5, 0.45),
			NumberSequenceKeypoint.new(0.6, 1),
			NumberSequenceKeypoint.new(1, 1),
		}),
	})
	local glint: Frame = Create("Frame", {
		Name = "Glint",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Children = { Style.corner(radius), band },
	})
	-- Crosses in the first second or so; the rest of the loop is off the button.
	Motion.loop(band, 5, { Offset = Vector2.new(7, 0) })
	return glint
end

return Glint
