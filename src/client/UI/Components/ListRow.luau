--!nonstrict
-- Navigation row: icon tile, title, one-line description and a chevron
-- (the Host Actions list pattern from the references).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Interact = require(script.Parent.Parent.Core.Interact)

export type Props = {
	icon: string,
	title: string,
	subtitle: string?,
	tone: ("default" | "danger")?,
	showChevron: boolean?,
	layoutOrder: number?,
}

export type ListRow = {
	Instance: TextButton,
	Activated: Signal.Signal<>,
}

local ListRow = {}

function ListRow.new(props: Props): ListRow
	local danger = props.tone == "danger"
	local accent = if danger then Theme.Color.Danger else Theme.Color.Text
	local height = if props.subtitle then 64 else 52

	local focusRing = Style.stroke(Theme.Color.Gold, Theme.Size.FocusStrokeWidth)
	focusRing.Enabled = false

	local textColumn: Frame = Create("Frame", {
		Name = "Text",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -88, 1, 0),
		Children = {
			Style.list(
				Enum.FillDirection.Vertical,
				2,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.text("BodyStrong", props.title, {
				Name = "Title",
				TextColor3 = accent,
				LayoutOrder = 1,
			}),
		},
	})
	if props.subtitle then
		Style.text("Meta", props.subtitle, {
			Name = "Subtitle",
			LayoutOrder = 2,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Parent = textColumn,
		})
	end

	local root: TextButton = Create("TextButton", {
		Name = "ListRow",
		Text = "",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, height),
		LayoutOrder = props.layoutOrder or 0,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(2),
			Chunky.rim(),
			focusRing,
			Create("Frame", {
				Name = "IconTile",
				BackgroundColor3 = Theme.Color.CardRaised,
				Position = UDim2.new(0, 12, 0.5, -16),
				Size = UDim2.fromOffset(32, 32),
				Children = {
					Style.corner(8),
					Style.icon(props.icon, 18, accent, {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					}),
				},
			}),
			textColumn,
		},
	})
	if props.showChevron ~= false then
		Style.icon("chevron-right", 18, Theme.Color.TextMuted, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -14, 0.5, 0),
			Parent = root,
		})
	end

	Interact.attach(root, {
		hover = function(v)
			root.BackgroundColor3 = if v then Theme.Color.CardHover else Theme.Color.Card
		end,
		focus = function(v)
			focusRing.Enabled = v
		end,
	})

	local activated = Signal.new() :: Signal.Signal<>
	root.Activated:Connect(function()
		activated:Fire()
	end)

	return { Instance = root, Activated = activated }
end

return ListRow
