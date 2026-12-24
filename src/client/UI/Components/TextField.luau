--!nonstrict
-- Single-line text input with a placeholder and a live character counter.
-- Focus shows the gold ring, like every other control.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)

export type Props = {
	placeholder: string,
	maxLength: number,
	uppercase: boolean?, -- for codes
	showCounter: boolean?,
	layoutOrder: number?,
}

export type TextField = {
	Instance: Frame,
	Changed: Signal.Signal<string>,
	Submitted: Signal.Signal<string>,
	getText: (self: TextField) -> string,
	setText: (self: TextField, text: string) -> (),
	setDisabled: (self: TextField, disabled: boolean) -> (),
	focus: (self: TextField) -> (),
}

local TextField = {}

function TextField.new(props: Props): TextField
	local changed = Signal.new() :: Signal.Signal<string>
	local submitted = Signal.new() :: Signal.Signal<string>
	local showCounter = props.showCounter ~= false

	local ring = Chunky.rim()
	local counter = Style.text("Meta", `0/{props.maxLength}`, {
		Name = "Counter",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(48, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = showCounter,
	})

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
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, if showCounter then -80 else -28, 1, 0),
	})

	local root: Frame = Create("Frame", {
		Name = "TextField",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, Theme.Size.ControlHeight),
		LayoutOrder = props.layoutOrder or 0,
		Children = {
			Style.corner(Theme.Radius.Control),
			ring,
			box,
			counter,
		},
	})

	box:GetPropertyChangedSignal("Text"):Connect(function()
		local text = box.Text
		if props.uppercase and string.upper(text) ~= text then
			box.Text = string.upper(text)
			return
		end
		-- Enforce the length limit in characters, not bytes.
		local length = utf8.len(text)
		if length and length > props.maxLength then
			box.Text = string.sub(text, 1, (utf8.offset(text, props.maxLength + 1) :: number) - 1)
			return
		end
		counter.Text = `{length or 0}/{props.maxLength}`
		changed:Fire(text)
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

	local self = { Instance = root, Changed = changed, Submitted = submitted } :: TextField

	function self:getText(): string
		return box.Text
	end

	function self:setText(text: string)
		box.Text = text
	end

	function self:setDisabled(disabled: boolean)
		box.TextEditable = not disabled
		box.TextTransparency = if disabled then Theme.Transparency.Disabled else 0
	end

	function self:focus()
		box:CaptureFocus()
	end

	return self
end

return TextField
