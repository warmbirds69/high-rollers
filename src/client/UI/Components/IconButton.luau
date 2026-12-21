--!nonstrict
-- Square icon button with an optional count badge (top-right, gold).
-- Variants: "surface" (charcoal pill), "ghost" (no fill until hovered), "active" (purple, selected state).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)
local Icons = require(script.Parent.Parent.Core.Icons)

export type Variant = "surface" | "ghost" | "active"

export type Props = {
	icon: string,
	variant: Variant?,
	size: number?,
	badge: number?,
	layoutOrder: number?,
	accessibleName: string, -- used as the button's Name for debugging and testing
}

export type IconButton = {
	Instance: ImageButton,
	Activated: Signal.Signal<>,
	setBadge: (self: IconButton, count: number?) -> (),
	setIcon: (self: IconButton, name: string) -> (),
	setVariant: (self: IconButton, variant: Variant) -> (),
}

local IconButton = {}

function IconButton.new(props: Props): IconButton
	local size = props.size or Theme.Size.IconButton
	local variant: Variant = props.variant or "surface"
	local hovering = false

	local icon = Style.icon(props.icon, math.floor(size * 0.5), Theme.Color.Text, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})

	local badgeLabel = Style.text("Label", "", {
		Name = "Count",
		TextColor3 = Theme.Color.TextOnGold,
		TextSize = 11,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local badge: Frame = Create("Frame", {
		Name = "Badge",
		BackgroundColor3 = Theme.Color.Gold,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -4, 0, 4),
		Size = UDim2.fromOffset(0, 18),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		ZIndex = 2,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.padding(0, 5),
			Style.stroke(Theme.Color.Panel, 2),
			Create("UISizeConstraint", { MinSize = Vector2.new(18, 18) }),
			badgeLabel,
		},
	})

	local focusRing = Style.stroke(Theme.Color.Gold, Theme.Size.FocusStrokeWidth)
	focusRing.Enabled = false
	local scale = Create("UIScale", {})

	local root: ImageButton = Create("ImageButton", {
		Name = props.accessibleName,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = props.layoutOrder or 0,
		Image = "",
		Children = {
			Style.corner(Theme.Radius.Control),
			scale,
			focusRing,
			icon,
			badge,
		},
	})

	local function refresh()
		local fill, alpha, tint
		if variant == "active" then
			fill, alpha, tint = Theme.Color.Purple, 0, Color3.new(1, 1, 1)
		elseif variant == "ghost" then
			fill, alpha, tint = Theme.Color.CardHover, if hovering then 0 else 1, Theme.Color.Text
		else
			fill, alpha, tint =
				if hovering then Theme.Color.CardHover else Theme.Color.Card, 0, Theme.Color.Text
		end
		Motion.play(root, "Hover", { BackgroundColor3 = fill, BackgroundTransparency = alpha })
		icon.ImageColor3 = tint
	end

	Interact.attach(root, {
		hover = function(v)
			hovering = v
			refresh()
		end,
		press = function(v)
			Motion.play(scale, "Press", { Scale = if v then 0.94 else 1 })
		end,
		focus = function(v)
			focusRing.Enabled = v
		end,
	})

	local activated = Signal.new() :: Signal.Signal<>
	root.Activated:Connect(function()
		activated:Fire()
	end)

	local self = { Instance = root, Activated = activated } :: IconButton

	function self:setBadge(count: number?)
		if count and count > 0 then
			badge.Visible = true
			badgeLabel.Text = if count > 99 then "99+" else tostring(count)
		else
			badge.Visible = false
		end
	end

	function self:setIcon(name: string)
		Icons.apply(icon, name)
	end

	function self:setVariant(v: Variant)
		variant = v
		refresh()
	end

	self:setBadge(props.badge)
	refresh()
	return self
end

return IconButton
