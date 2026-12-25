--!nonstrict
-- Round mic-off badge on pictures and above heads in the room. Dark = they muted
-- themselves (or sit in the audience); red = the host or a mod muted them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)

local MutedBadge = {}

function MutedBadge.new(size: number, byStaff: boolean): Frame
	-- Drawn twice: the thin lines look faint at this size.
	local function glyph(): ImageLabel
		return Style.icon("mic-off", math.floor(size * 0.62), Theme.Color.Text, {
			ZIndex = 2,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
		})
	end
	return Create("Frame", {
		Name = if byStaff then "MutedByStaff" else "Muted",
		BackgroundColor3 = if byStaff then Theme.Color.Danger else Theme.Color.Base,
		Size = UDim2.fromOffset(size, size),
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.stroke(Theme.Color.Text, 1.5, 0.2),
			glyph(),
			glyph(),
		},
	})
end

return MutedBadge
