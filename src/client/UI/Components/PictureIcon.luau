--!nonstrict
-- The "picture" icon (a framed hill and sun), drawn from parts because the icon atlases have none.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)

local PictureIcon = {}

function PictureIcon.new(size: number, color: Color3?, props: { [string]: any }?): Frame
	local tint = color or Theme.Color.Text
	local line = math.max(1.5, size * 0.08)
	local hill = Style.icon("chevron-down", size, tint, {
		Name = "Hill",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.62),
	})
	-- Pointing up: read bottom to top.
	hill.ImageRectOffset += Vector2.new(0, hill.ImageRectSize.Y)
	hill.ImageRectSize *= Vector2.new(1, -1)
	local root = Create("Frame", {
		Name = "PictureIcon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		Children = {
			Create("Frame", {
				Name = "Edge",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.84, 0.72),
				Children = { Style.corner(math.floor(size * 0.14)), Style.stroke(tint, line) },
			}),
			Create("Frame", {
				Name = "Sun",
				BackgroundColor3 = tint,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.28, 0.34),
				Size = UDim2.fromScale(0.15, 0.15),
				Children = { Style.corner(Theme.Radius.Pill) },
			}),
			hill,
		},
	})
	for key, value in (props or {}) :: any do
		root[key] = value
	end
	return root
end

return PictureIcon
