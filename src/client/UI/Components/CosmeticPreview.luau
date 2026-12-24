--!nonstrict
-- A small picture of what a border, frame or title (Config/Cosmetics) looks like on you.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local CosmeticStyle = require(script.Parent.Parent.Core.CosmeticStyle)

local CosmeticPreview = {}

CosmeticPreview.SIZE = 44

local function headshot(): string
	return `rbxthumb://type=AvatarHeadShot&id={Players.LocalPlayer.UserId}&w=150&h=150`
end

function CosmeticPreview.new(item: Cosmetics.Item, layoutOrder: number): GuiObject
	if item.kind == "title" then
		local color = if item.colors[1] then Color3.fromHex(item.colors[1]) else Theme.Color.TextMuted
		local holder = Create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(CosmeticPreview.SIZE, CosmeticPreview.SIZE),
			LayoutOrder = layoutOrder,
			Children = {
				Style.icon(if item.colors[1] then "star" else "x", 22, color, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				}),
			},
		})
		return holder
	end
	local image = Create("ImageLabel", {
		BackgroundColor3 = Theme.Color.CardRaised,
		Image = headshot(),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	local holder = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(CosmeticPreview.SIZE, CosmeticPreview.SIZE),
		LayoutOrder = layoutOrder,
		Children = { image },
	})
	if item.kind == "border" then
		-- The halo as it looks while you talk.
		local glow = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 10, 1, 10),
			BackgroundTransparency = 0.25,
			ZIndex = 1,
			Children = { Style.corner(Theme.Radius.Pill) },
			Parent = holder,
		})
		CosmeticStyle.paint(glow, item)
	else
		local ring = Style.stroke(Theme.Color.Line, 3)
		ring.Parent = image
		CosmeticStyle.paint(ring, item)
	end
	return holder
end

return CosmeticPreview
