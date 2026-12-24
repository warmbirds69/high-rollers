--!strict
-- Shared building blocks (corners, strokes, padding, layouts, text) styled from Theme.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Create)
local Icons = require(script.Parent.Icons)
local Viewport = require(script.Parent.Viewport)

local PHONE_MIN_TEXT = 14

local Style = {}

function Style.corner(radius: number?): UICorner
	return Create("UICorner", { CornerRadius = UDim.new(0, radius or Theme.Radius.Control) })
end

function Style.stroke(color: Color3?, thickness: number?, transparency: number?): UIStroke
	return Create("UIStroke", {
		Color = color or Theme.Color.Line,
		Thickness = thickness or Theme.Size.StrokeWidth,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Style.padding(top: number, right: number?, bottom: number?, left: number?): UIPadding
	local r = right or top
	return Create("UIPadding", {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, r),
		PaddingBottom = UDim.new(0, bottom or top),
		PaddingLeft = UDim.new(0, left or r),
	})
end

function Style.list(
	direction: Enum.FillDirection,
	gap: number,
	horizontal: Enum.HorizontalAlignment?,
	vertical: Enum.VerticalAlignment?
): UIListLayout
	return Create("UIListLayout", {
		FillDirection = direction,
		Padding = UDim.new(0, gap),
		HorizontalAlignment = horizontal or Enum.HorizontalAlignment.Left,
		VerticalAlignment = vertical or Enum.VerticalAlignment.Top,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

export type TextKind = "Title" | "Heading" | "CardTopic" | "Body" | "BodyStrong" | "Meta" | "Label" | "Button"

local FONTS: { [TextKind]: Font } = {
	Title = Theme.Font.Title,
	Heading = Theme.Font.Heading,
	CardTopic = Theme.Font.Heading,
	Body = Theme.Font.Body,
	BodyStrong = Theme.Font.BodyStrong,
	Meta = Theme.Font.Meta,
	Label = Theme.Font.Label,
	Button = Theme.Font.Button,
}

local SIZES: { [TextKind]: number } = {
	Title = Theme.TextSize.Title,
	Heading = Theme.TextSize.Heading,
	CardTopic = Theme.TextSize.CardTopic,
	Body = Theme.TextSize.Body,
	BodyStrong = Theme.TextSize.Body,
	Meta = Theme.TextSize.Meta,
	Label = Theme.TextSize.Label,
	Button = Theme.TextSize.Body,
}

-- A TextLabel in one of the type styles. Extra props override the defaults.
function Style.text(kind: TextKind, text: string, props: Create.Props?): TextLabel
	local base: Create.Props = {
		BackgroundTransparency = 1,
		FontFace = FONTS[kind],
		TextSize = SIZES[kind],
		TextColor3 = if kind == "Meta" or kind == "Label" then Theme.Color.TextMuted else Theme.Color.Text,
		Text = text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.fromOffset(0, 0),
		TextWrapped = false,
		RichText = false,
	}
	if props then
		for key, value in props do
			base[key] = value
		end
	end
	-- Everything is drawn smaller on a phone (see Viewport), so small print starts bigger.
	if Viewport.isPhone() then
		base.TextSize = math.max(base.TextSize :: number, PHONE_MIN_TEXT)
	end
	return Create("TextLabel", base)
end

-- An icon from the atlas, tinted.
function Style.icon(name: string, size: number?, color: Color3?, props: Create.Props?): ImageLabel
	local s = size or Theme.Size.Icon
	local image: ImageLabel = Create("ImageLabel", {
		Name = "Icon",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(s, s),
		ImageColor3 = color or Theme.Color.Text,
	})
	Icons.apply(image, name)
	if props then
		for key, value in props do
			(image :: any)[key] = value
		end
	end
	return image
end

-- Full-colour, outlined art (see Icons.applyArt). Never tinted.
function Style.art(name: string, size: number, props: Create.Props?): ImageLabel
	local image: ImageLabel = Create("ImageLabel", {
		Name = "Art",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
	})
	Icons.applyArt(image, name)
	if props then
		for key, value in props do
			(image :: any)[key] = value
		end
	end
	return image
end

-- Invisible frame used as a flexible spacer inside list layouts.
function Style.spacer(width: number, height: number, order: number?): Frame
	return Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, height),
		LayoutOrder = order or 0,
	})
end

return Style
