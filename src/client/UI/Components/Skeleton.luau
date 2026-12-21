--!nonstrict
-- Loading placeholder with a slow shimmer. Shown while real data loads, never instead of it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)

local Skeleton = {}

function Skeleton.new(size: UDim2, radius: number?, layoutOrder: number?): Frame
	local gradient: UIGradient = Create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Color.Card),
			ColorSequenceKeypoint.new(0.5, Theme.Color.CardRaised),
			ColorSequenceKeypoint.new(1, Theme.Color.Card),
		}),
		Offset = Vector2.new(-1, 0),
	})
	local frame: Frame = Create("Frame", {
		Name = "Skeleton",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = size,
		LayoutOrder = layoutOrder or 0,
		Children = { Style.corner(radius or Theme.Radius.Control), gradient },
	})
	Motion.loop(gradient, 1.4, { Offset = Vector2.new(1, 0) })
	return frame
end

return Skeleton
