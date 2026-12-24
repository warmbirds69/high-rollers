--!nonstrict
-- Square icon button with an optional count badge (top-right, gold).
-- Variants: "surface" (chunky charcoal tile), "ghost" (no fill until hovered), "active"
-- (purple, selected state), "danger" (red tile: close buttons), "feature" (bright purple
-- with a glint passing over it now and then: the one button we want people to notice).
-- With `label` the icon moves up and a short outlined caption sits under it (HUD rail).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)
local Icons = require(script.Parent.Parent.Core.Icons)
local Chunky = require(script.Parent.Parent.Core.Chunky)

export type Variant = "surface" | "ghost" | "active" | "danger" | "feature"

export type Props = {
	icon: string,
	art: string?, -- full-colour icon, instead of `icon`
	label: string?,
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

	local place = {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, if props.label then 0.38 else 0.5),
	}
	local icon = if props.art
		then Style.art(props.art, math.floor(size * (if props.label then 0.66 else 0.72)), place)
		else Style.icon(props.icon, math.floor(size * 0.6), Theme.Color.Text, place)
	local caption: TextLabel? = nil
	if props.label then
		caption = Style.text("Button", props.label, {
			Name = "Caption",
			TextSize = if variant == "feature" then 14 else 11,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -3),
			ZIndex = 2,
		})
		Chunky.ink(caption :: TextLabel)
	end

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
			Chunky.outline(2),
			Create("UISizeConstraint", { MinSize = Vector2.new(18, 18) }),
			badgeLabel,
		},
	})

	local outline = Chunky.outline()
	local rim = Chunky.rim()
	local bevel = Chunky.bevel()
	local focused = false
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
			outline,
			rim,
			bevel,
			icon,
			caption :: any,
			badge,
		},
	})

	if variant == "feature" then
		rim.Thickness = Theme.Size.RimWidth + 1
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
		Create("Frame", {
			Name = "Glint",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			Children = { Style.corner(Theme.Radius.Control), band },
			Parent = root,
		})
		-- Crosses the tile in the first second or so; the rest of the loop is off it.
		Motion.loop(band, 5, { Offset = Vector2.new(7, 0) })
	end

	local function refresh()
		local fill, alpha, tint
		if variant == "feature" then
			fill, alpha, tint =
				if hovering then Theme.Color.PurpleSoft else Theme.Color.PurpleBright, 0, Color3.new(1, 1, 1)
		elseif variant == "active" then
			fill, alpha, tint = Theme.Color.PurpleBright, 0, Color3.new(1, 1, 1)
		elseif variant == "danger" then
			fill, alpha, tint =
				if hovering then Theme.Color.DangerSoft else Theme.Color.Danger, 0, Color3.new(1, 1, 1)
		elseif variant == "ghost" then
			fill, alpha, tint = Theme.Color.CardHover, if hovering then 0 else 1, Theme.Color.Text
		else
			fill, alpha, tint =
				if hovering then Theme.Color.Rim:Lerp(Color3.new(1, 1, 1), 0.15) else Theme.Color.ButtonDark,
				0,
				Theme.Color.Text
		end
		Motion.play(root, "Hover", { BackgroundColor3 = fill, BackgroundTransparency = alpha })
		if not props.art then
			icon.ImageColor3 = tint
		end
		local solid = variant ~= "ghost"
		outline.Enabled = solid
		bevel.Enabled = solid
		rim.Enabled = solid or focused
		rim.Color = if focused
			then Color3.new(1, 1, 1)
			elseif variant == "active" then Theme.Color.PurpleSoft
			elseif variant == "danger" then Theme.Color.DangerSoft
			elseif variant == "feature" then Theme.Color.GoldSoft
			else Theme.Color.Gold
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
			focused = v
			refresh()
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
