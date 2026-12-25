--!nonstrict
-- Small rounded tag: categories, room state, role names, filters.
-- Tones: neutral (charcoal), gold (featured), purple (state / selected), danger (full,
-- banned), blue (mods).
-- A removable chip shows an x and fires Removed (used for selected categories).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Interact = require(script.Parent.Parent.Core.Interact)

export type Tone = "neutral" | "gold" | "purple" | "danger" | "blue"

export type Props = {
	text: string,
	tone: Tone?,
	icon: string?,
	removable: boolean?,
	layoutOrder: number?,
}

export type Chip = {
	Instance: Frame,
	Removed: Signal.Signal<>,
	setText: (self: Chip, text: string) -> (),
	setTone: (self: Chip, tone: Tone) -> (),
}

type ToneColors = { fill: Color3, fillAlpha: number, text: Color3, stroke: Color3 }

local TONES: { [Tone]: ToneColors } = {
	neutral = { fill = Theme.Color.Card, fillAlpha = 0, text = Theme.Color.Text, stroke = Theme.Color.Line },
	gold = {
		fill = Theme.Color.Gold,
		fillAlpha = 0.85,
		text = Theme.Color.GoldSoft,
		stroke = Theme.Color.Gold,
	},
	purple = {
		fill = Theme.Color.PurpleDeep,
		fillAlpha = 0,
		text = Theme.Color.PurpleSoft,
		stroke = Theme.Color.Purple,
	},
	danger = {
		fill = Theme.Color.Danger,
		fillAlpha = 0.85,
		text = Theme.Color.DangerSoft,
		stroke = Theme.Color.Danger,
	},
	blue = {
		fill = Theme.Color.Blue,
		fillAlpha = 0,
		text = Color3.new(1, 1, 1),
		stroke = Theme.Color.Blue,
	},
}

local Chip = {}

function Chip.new(props: Props): Chip
	local removed = Signal.new() :: Signal.Signal<>

	local label = Style.text("Meta", props.text, { Name = "Label", LayoutOrder = 2 })
	local icon: ImageLabel? = nil
	if props.icon then
		icon = Style.icon(props.icon, 14, nil, { LayoutOrder = 1 })
	end
	local stroke = Style.stroke()

	local root: Frame = Create("Frame", {
		Name = "Chip",
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = props.layoutOrder or 0,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.padding(0, 10, 0, if props.icon then 8 else 10),
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			stroke,
			icon :: any,
			label,
		},
	})

	if props.removable then
		local remove: ImageButton = Create("ImageButton", {
			Name = "Remove",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(16, 16),
			LayoutOrder = 3,
			Image = "",
		})
		local glyph = Style.icon("x", 14, Theme.Color.TextMuted, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
		})
		glyph.Parent = remove
		Interact.attach(remove, {
			hover = function(v)
				glyph.ImageColor3 = if v then Theme.Color.Text else Theme.Color.TextMuted
			end,
		})
		remove.Activated:Connect(function()
			removed:Fire()
		end)
		remove.Parent = root
	end

	local self = { Instance = root, Removed = removed } :: Chip

	function self:setText(text: string)
		label.Text = text
	end

	function self:setTone(tone: Tone)
		local colors = TONES[tone]
		root.BackgroundColor3 = colors.fill
		root.BackgroundTransparency = colors.fillAlpha
		label.TextColor3 = colors.text
		stroke.Color = colors.stroke
		stroke.Transparency = if tone == "neutral" then 0 else 0.4
		if icon then
			icon.ImageColor3 = colors.text
		end
	end

	self:setTone(props.tone or "neutral")
	return self
end

return Chip
