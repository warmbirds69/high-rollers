--!nonstrict
-- Text button in four variants:
--   primary   gold, for the one main action on a screen
--   secondary charcoal with a border
--   danger    red, for leave / kick / report
--   ghost     no fill, for low-emphasis actions
-- Filled variants are chunky: dark outline, bright rim, bevel and outlined lettering.
-- States: hover, pressed, focused (gold ring), disabled, loading.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)
local Chunky = require(script.Parent.Parent.Core.Chunky)

export type Variant = "primary" | "secondary" | "danger" | "ghost"
export type Size = "medium" | "large"

export type Props = {
	text: string,
	variant: Variant?,
	size: Size?,
	icon: string?, -- white glyph
	art: string?, -- full-colour icon, instead of `icon`
	width: UDim?, -- omit to size to content
	layoutOrder: number?,
}

export type Button = {
	Instance: TextButton,
	Activated: Signal.Signal<>,
	setText: (self: Button, text: string) -> (),
	setDisabled: (self: Button, disabled: boolean) -> (),
	setLoading: (self: Button, loading: boolean) -> (),
	setIconOnly: (self: Button, iconOnly: boolean) -> (), -- needs an icon or art
}

type Colors = {
	fill: Color3,
	fillHover: Color3,
	fillPress: Color3,
	fillAlpha: number,
	text: Color3,
	rim: Color3?, -- nil = flat, no outline
}

local function lighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

local VARIANTS: { [Variant]: Colors } = {
	primary = {
		fill = Theme.Color.GoldBright,
		fillHover = lighten(Theme.Color.GoldBright, 0.2),
		fillPress = Theme.Color.Gold,
		fillAlpha = 0,
		text = Color3.new(1, 1, 1),
		rim = lighten(Theme.Color.GoldBright, 0.5),
	},
	secondary = {
		fill = Theme.Color.ButtonDark,
		fillHover = lighten(Theme.Color.ButtonDark, 0.12),
		fillPress = Theme.Color.CardRaised,
		fillAlpha = 0,
		text = Theme.Color.Text,
		rim = lighten(Theme.Color.ButtonDark, 0.22),
	},
	danger = {
		fill = Theme.Color.Danger,
		fillHover = lighten(Theme.Color.Danger, 0.1),
		fillPress = Theme.Color.Danger:Lerp(Color3.new(0, 0, 0), 0.15),
		fillAlpha = 0,
		text = Color3.new(1, 1, 1),
		rim = lighten(Theme.Color.Danger, 0.4),
	},
	ghost = {
		fill = Theme.Color.CardHover,
		fillHover = Theme.Color.CardHover,
		fillPress = Theme.Color.CardRaised,
		fillAlpha = 1, -- invisible until hovered
		text = Theme.Color.TextMuted,
	},
}

local Button = {}

function Button.new(props: Props): Button
	local variant: Variant = props.variant or "secondary"
	local colors = VARIANTS[variant]
	local height = if props.size == "large" then Theme.Size.ControlHeightLarge else Theme.Size.ControlHeight
	local textSize = if props.size == "large" then Theme.TextSize.CardTopic else Theme.TextSize.Body

	local disabled, loading, hovering = false, false, false

	local label = Style.text("Button", props.text, {
		Name = "Label",
		TextColor3 = colors.text,
		TextSize = textSize,
		LayoutOrder = 2,
	})

	local icon: ImageLabel? = nil
	if props.art then
		icon = Style.art(props.art, Theme.Size.Icon + 6, { LayoutOrder = 1 })
	elseif props.icon then
		icon = Style.icon(props.icon, Theme.Size.Icon, colors.text, { LayoutOrder = 1 })
	end

	local spinner = Style.icon("loader-circle", Theme.Size.Icon, colors.text, {
		Name = "Spinner",
		Visible = false,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})
	local spinTween: Tween? = nil

	local content = Create("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = if props.width then UDim2.fromScale(1, 1) else UDim2.fromScale(0, 1),
		AutomaticSize = if props.width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
			icon :: any,
			label,
		},
	})

	local scale = Create("UIScale", { Name = "PressScale" })

	local root: TextButton = Create("TextButton", {
		Name = "Button",
		Text = "",
		BackgroundColor3 = colors.fill,
		BackgroundTransparency = colors.fillAlpha,
		Size = UDim2.new(props.width or UDim.new(0, 0), UDim.new(0, height)),
		AutomaticSize = if props.width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
		LayoutOrder = props.layoutOrder or 0,
		Children = {
			Style.corner(Theme.Radius.Control),
			Style.padding(0, if props.size == "large" then Theme.Space.XL else Theme.Space.L),
			scale,
			content,
			spinner,
		},
	})
	-- The rim doubles as the focus ring (white while focused).
	local ink: UIStroke? = nil
	local rim: UIStroke
	if colors.rim then
		rim = Chunky.dress(root, colors.rim)
		ink = Chunky.ink(label)
	else
		rim = Chunky.rim(Color3.new(1, 1, 1))
		rim.Enabled = false
		rim.Parent = root
	end
	local focused = false

	local activated = Signal.new() :: Signal.Signal<>

	local function refresh()
		local fill = if hovering and not disabled then colors.fillHover else colors.fill
		local alpha = colors.fillAlpha
		if disabled and colors.rim then
			fill = Theme.Color.CardRaised -- greyed out, still solid over the room
		end
		if variant == "ghost" and hovering and not disabled then
			alpha = 0
		end
		-- One tween to the final look (setting the disabled transparency after the tween
		-- started made the button flicker when refreshed repeatedly).
		Motion.play(root, "Hover", { BackgroundColor3 = fill, BackgroundTransparency = alpha })
		local textColor = if variant == "ghost" and hovering then Theme.Color.Text else colors.text
		label.TextColor3 = textColor
		if icon and not props.art then
			icon.ImageColor3 = textColor
		end
		if colors.rim then
			rim.Color = if focused
				then Color3.new(1, 1, 1)
				elseif disabled then Theme.Color.Rim
				else colors.rim
		else
			rim.Enabled = focused
		end
		local dim = if disabled then Theme.Transparency.Disabled else 0
		label.TextTransparency = if loading then 1 else dim
		if ink then
			ink.Transparency = if loading then 1 else dim
		end
		if icon then
			icon.ImageTransparency = if loading then 1 else dim
		end
	end

	Interact.attach(root, {
		hover = function(v)
			hovering = v
			refresh()
		end,
		press = function(v)
			if disabled or loading then
				-- Disabled by its own press: still let go of it, or it stays small.
				if not v then
					Motion.play(scale, "Press", { Scale = 1 })
				end
				return
			end
			Motion.play(scale, "Press", { Scale = if v then Theme.PressScale else 1 })
			Motion.play(
				root,
				"Press",
				{ BackgroundColor3 = if v then colors.fillPress else colors.fillHover }
			)
		end,
		focus = function(v)
			focused = v
			refresh()
		end,
	})

	root.Activated:Connect(function()
		if not disabled and not loading then
			activated:Fire()
		end
	end)

	local self = { Instance = root, Activated = activated } :: Button

	function self:setText(text: string)
		if label.Text == text then
			return
		end
		label.Text = text
	end

	function self:setDisabled(value: boolean)
		if disabled == value then
			return
		end
		disabled = value
		root.Active = not value
		root.Selectable = not value
		refresh()
	end

	function self:setLoading(value: boolean)
		loading = value
		spinner.Visible = value
		if value then
			spinner.Rotation = 0
			spinTween = Motion.loop(spinner, 0.9, { Rotation = 360 })
		elseif spinTween then
			spinTween:Cancel()
			spinTween = nil
		end
		refresh()
	end

	function self:setIconOnly(iconOnly: boolean)
		label.Visible = not iconOnly
	end

	refresh()
	return self
end

return Button
