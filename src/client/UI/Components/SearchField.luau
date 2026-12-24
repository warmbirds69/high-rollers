--!nonstrict
-- Search input with icon, placeholder, clear button and a debounced Changed signal.
-- Focus shows the gold ring, like every other control.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Interact = require(script.Parent.Parent.Core.Interact)

export type Props = {
	placeholder: string,
	maxLength: number?,
	debounceSeconds: number?,
	width: UDim?,
	layoutOrder: number?,
}

export type SearchField = {
	Instance: Frame,
	Changed: Signal.Signal<string>, -- debounced
	Submitted: Signal.Signal<string>, -- Enter pressed
	getText: (self: SearchField) -> string,
	setText: (self: SearchField, text: string) -> (),
	focus: (self: SearchField) -> (),
}

local SearchField = {}

function SearchField.new(props: Props): SearchField
	local maxLength = props.maxLength or 60
	local debounce = props.debounceSeconds or 0.25
	local changed = Signal.new() :: Signal.Signal<string>
	local submitted = Signal.new() :: Signal.Signal<string>

	local ring = Chunky.rim()

	local box: TextBox = Create("TextBox", {
		Name = "Input",
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = Theme.Font.Body,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		PlaceholderText = props.placeholder,
		PlaceholderColor3 = Theme.Color.TextMuted,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Size = UDim2.new(1, -60, 1, 0),
		Position = UDim2.fromOffset(36, 0),
	})

	local clear: ImageButton = Create("ImageButton", {
		Name = "Clear",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(20, 20),
		Image = "",
		Visible = false,
		Children = {
			Style.icon("x", 16, Theme.Color.TextMuted, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		},
	})
	Interact.attach(clear, {})

	local root: Frame = Create("Frame", {
		Name = "SearchField",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(props.width or UDim.new(1, 0), UDim.new(0, Theme.Size.ControlHeight)),
		LayoutOrder = props.layoutOrder or 0,
		Children = {
			Style.corner(Theme.Radius.Control),
			ring,
			Style.icon("search", 18, Theme.Color.TextMuted, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 12, 0.5, 0),
			}),
			box,
			clear,
		},
	})

	local generation = 0
	box:GetPropertyChangedSignal("Text"):Connect(function()
		-- Enforce the length limit in characters, not bytes.
		local length = utf8.len(box.Text)
		if length and length > maxLength then
			box.Text = string.sub(box.Text, 1, (utf8.offset(box.Text, maxLength + 1) :: number) - 1)
			return
		end
		clear.Visible = box.Text ~= ""
		generation += 1
		local mine = generation
		task.delay(debounce, function()
			if mine == generation then
				changed:Fire(box.Text)
			end
		end)
	end)
	box.Focused:Connect(function()
		ring.Color = Theme.Color.Gold
		ring.Thickness = Theme.Size.FocusStrokeWidth
	end)
	box.FocusLost:Connect(function(enterPressed)
		ring.Color = Theme.Color.Rim
		ring.Thickness = Theme.Size.RimWidth
		if enterPressed then
			submitted:Fire(box.Text)
		end
	end)
	clear.Activated:Connect(function()
		box.Text = ""
		box:CaptureFocus()
	end)

	local self = { Instance = root, Changed = changed, Submitted = submitted } :: SearchField

	function self:getText(): string
		return box.Text
	end

	function self:setText(text: string)
		box.Text = text
	end

	function self:focus()
		box:CaptureFocus()
	end

	return self
end

return SearchField
