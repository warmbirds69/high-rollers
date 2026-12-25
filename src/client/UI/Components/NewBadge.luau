--!nonstrict
-- The red "NEW" tag on passes that came out recently (Config/Passes `newUntil`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Motion = require(script.Parent.Parent.Core.Motion)

local NewBadge = {}

local BEAT = TweenInfo.new(0.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

function NewBadge.new(textSize: number, props: { [string]: any }?): Frame
	local scale: UIScale = Create("UIScale", {})
	local label = Style.text("Button", "NEW", { TextSize = textSize, TextColor3 = Color3.new(1, 1, 1) })
	Chunky.ink(label)
	local root: Frame = Create("Frame", {
		Name = "New",
		BackgroundColor3 = Theme.Color.Danger,
		AutomaticSize = Enum.AutomaticSize.XY,
		Rotation = -6,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.padding(math.floor(textSize * 0.2), math.floor(textSize * 0.55)),
			Chunky.outline(2),
			Chunky.rim(Theme.Color.DangerSoft),
			scale,
			label,
		},
	})
	for key, value in (props or {}) :: any do
		(root :: any)[key] = value
	end
	if not Motion.isReduced() then
		TweenService:Create(scale, BEAT, { Scale = 1.1 }):Play()
	end
	return root
end

return NewBadge
