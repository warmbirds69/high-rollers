--!strict
-- Design tokens for HIGH ROLLERS. Every colour, font, size, radius and motion value
-- used by the UI comes from here so menus and rooms share one identity.

local Palette = require(script.Palette)

local Theme = {}

Theme.Palette = Palette

local function c(hex: string): Color3
	return Color3.fromHex(hex)
end

Theme.Color = table.freeze({
	Base = c(Palette.Base),
	Panel = c(Palette.Panel),
	Card = c(Palette.Card),
	CardHover = c(Palette.CardHover),
	CardRaised = c(Palette.CardRaised),
	Line = c(Palette.Line),
	ButtonDark = c(Palette.ButtonDark),
	Outline = c(Palette.Outline),
	Rim = c(Palette.Rim),
	PictureEdge = c(Palette.PictureEdge),
	Gold = c(Palette.Gold),
	GoldSoft = c(Palette.GoldSoft),
	GoldBright = c(Palette.GoldBright),
	GoldPressed = c(Palette.GoldPressed),
	Purple = c(Palette.Purple),
	PurpleBright = c(Palette.PurpleBright),
	PurpleSoft = c(Palette.PurpleSoft),
	PurpleDeep = c(Palette.PurpleDeep),
	Text = c(Palette.Text),
	TextMuted = c(Palette.TextMuted),
	TextOnGold = c(Palette.TextOnGold),
	Danger = c(Palette.Danger),
	DangerSoft = c(Palette.DangerSoft),
	Success = c(Palette.Success),
	Blue = c(Palette.Blue),
})

-- 0 = opaque, 1 = invisible (Roblox convention)
Theme.Transparency = table.freeze({
	Panel = 0.08,
	ScreenDim = 0.45,
	Line = 0,
	Disabled = 0.5,
})

-- Built-in Roblox font families, so nothing needs uploading.
Theme.Font = table.freeze({
	Title = Font.fromName("Montserrat", Enum.FontWeight.Heavy),
	Heading = Font.fromName("Montserrat", Enum.FontWeight.ExtraBold),
	Button = Font.fromName("Montserrat", Enum.FontWeight.ExtraBold),
	Body = Font.fromName("BuilderSans", Enum.FontWeight.Regular),
	BodyStrong = Font.fromName("BuilderSans", Enum.FontWeight.SemiBold),
	Meta = Font.fromName("BuilderSans", Enum.FontWeight.Medium),
	Label = Font.fromName("BuilderSans", Enum.FontWeight.Bold),
})

-- Text sizes in pixels at UI scale 1.0
Theme.TextSize = table.freeze({
	Title = 28,
	Heading = 20,
	CardTopic = 18,
	Body = 15,
	Meta = 13,
	Label = 11, -- tiny uppercase labels such as LIVE
})

Theme.Radius = table.freeze({
	Panel = 16,
	Card = 12,
	Control = 10,
	Pill = 999,
})

-- Spacing scale (pixels)
Theme.Space = table.freeze({
	XXS = 2,
	XS = 4,
	S = 8,
	M = 12,
	L = 16,
	XL = 24,
	XXL = 32,
})

Theme.Size = table.freeze({
	ControlHeight = 40,
	ControlHeightLarge = 52,
	IconButton = 40,
	TopBarHeight = 44,
	Icon = 20,
	IconSmall = 16,
	PanelWidth = 480,
	StrokeWidth = 1,
	FocusStrokeWidth = 2,
	OutlineWidth = 3,
	RimWidth = 2,
})

export type MotionName = "Panel" | "Hover" | "Press" | "Fade" | "Toast" | "Indicator"

local motion: { [MotionName]: TweenInfo } = {
	Panel = TweenInfo.new(0.22, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Hover = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Press = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Fade = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Toast = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Indicator = TweenInfo.new(0.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
}
Theme.Motion = table.freeze(motion)

-- Panels rise this many pixels while fading in.
Theme.PanelRise = 8
-- Buttons scale to this while pressed.
Theme.PressScale = 0.97

return table.freeze(Theme)
