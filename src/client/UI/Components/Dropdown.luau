--!nonstrict
-- Select control. The option list opens in its layer's popover container so it is
-- never clipped by scrolling panels. Clicking outside, or choosing, closes it.
-- Gamepad: opening moves selection onto the current option.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)
local Layers = require(script.Parent.Parent.Core.Layers)

export type Option = { value: string, label: string, icon: string? }

export type Props = {
	options: { Option },
	selected: string,
	width: number?,
	layoutOrder: number?,
}

export type Dropdown = {
	Instance: TextButton,
	Changed: Signal.Signal<string>, -- fired only by user choice
	get: (self: Dropdown) -> string,
	set: (self: Dropdown, value: string) -> (), -- does not fire Changed
	close: (self: Dropdown) -> (),
}

local ROW_HEIGHT = 36
local MAX_VISIBLE_ROWS = 7

local Dropdown = {}

function Dropdown.new(props: Props): Dropdown
	assert(#props.options > 0, "Dropdown needs options")
	local width = props.width or 200
	local current = props.selected
	local changed = Signal.new() :: Signal.Signal<string>

	local function labelFor(value: string): string
		for _, option in props.options do
			if option.value == value then
				return option.label
			end
		end
		return value
	end

	local label = Style.text("BodyStrong", labelFor(current), {
		Name = "Value",
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.new(1, -28, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local chevron = Style.icon("chevron-down", 16, Theme.Color.TextMuted, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 0, 0.5, 0),
	})
	local border = Chunky.rim()
	local focusRing = Style.stroke(Theme.Color.Gold, Theme.Size.FocusStrokeWidth)
	focusRing.Enabled = false

	local root: TextButton = Create("TextButton", {
		Name = "Dropdown",
		Text = "",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(width, Theme.Size.ControlHeight),
		LayoutOrder = props.layoutOrder or 0,
		Children = {
			Style.corner(Theme.Radius.Control),
			Style.padding(0, Theme.Space.M),
			border,
			focusRing,
			label,
			chevron,
		},
	})

	local popover: Frame? = nil

	local self = { Instance = root, Changed = changed } :: Dropdown

	function self:close()
		if popover then
			popover:Destroy()
			popover = nil
			Motion.play(chevron, "Indicator", { Rotation = 0 })
			if GuiService.SelectedObject ~= nil then
				GuiService.SelectedObject = root
			end
		end
	end

	local function open()
		local container = Layers.popoverRootFor(root)
		if not container then
			return
		end
		local position = Layers.positionIn(container, root)
		local size = Layers.sizeOf(root)
		local rows = math.min(#props.options, MAX_VISIBLE_ROWS)

		local holder: Frame = Create("Frame", {
			Name = "DropdownPopover",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = container,
		})
		-- Click-away catcher behind the list.
		local catcher: TextButton = Create("TextButton", {
			Name = "Catcher",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Selectable = false,
			Parent = holder,
		})
		catcher.Activated:Connect(function()
			self:close()
		end)

		local list: ScrollingFrame = Create("ScrollingFrame", {
			Name = "Options",
			BackgroundColor3 = Theme.Color.Panel,
			Position = UDim2.fromOffset(
				position.X,
				position.Y + root.AbsoluteSize.Y + 6 * Layers.Scale:get()
			),
			Size = UDim2.fromOffset(size.X, rows * ROW_HEIGHT + 8),
			CanvasSize = UDim2.fromOffset(0, 0),
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 4,
			ScrollBarImageColor3 = Theme.Color.Line,
			BorderSizePixel = 0,
			ZIndex = 2,
			Children = {
				Style.corner(Theme.Radius.Control),
				Chunky.rim(Theme.Color.Gold),
				Style.padding(4),
				Style.list(Enum.FillDirection.Vertical, 0),
			},
			Parent = holder,
		})
		Layers.applyScale(list)

		local selectedRow: TextButton? = nil
		for i, option in props.options do
			local isCurrent = option.value == current
			local rowLabel = Style.text("Body", option.label, {
				Position = UDim2.fromOffset(if option.icon then 34 else 10, 0),
				Size = UDim2.new(1, -44, 1, 0),
				AutomaticSize = Enum.AutomaticSize.None,
				TextColor3 = if isCurrent then Theme.Color.GoldSoft else Theme.Color.Text,
				ZIndex = 3,
			})
			local row: TextButton = Create("TextButton", {
				Name = `Option_{option.value}`,
				Text = "",
				BackgroundColor3 = Theme.Color.CardHover,
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
				LayoutOrder = i,
				ZIndex = 3,
				Children = { Style.corner(8), rowLabel },
				Parent = list,
			})
			if option.icon then
				Style.icon(option.icon, 16, Theme.Color.TextMuted, {
					Position = UDim2.new(0, 10, 0.5, -8),
					ZIndex = 3,
					Parent = row,
				})
			end
			if isCurrent then
				Style.icon("check", 16, Theme.Color.Gold, {
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -10, 0.5, 0),
					ZIndex = 3,
					Parent = row,
				})
				selectedRow = row
			end
			Interact.attach(row, {
				hover = function(v)
					row.BackgroundTransparency = if v then 0 else 1
				end,
				focus = function(v)
					row.BackgroundTransparency = if v then 0 else 1
				end,
			})
			row.Activated:Connect(function()
				local changedValue = option.value ~= current
				current = option.value
				label.Text = option.label
				self:close()
				if changedValue then
					changed:Fire(current)
				end
			end)
		end

		popover = holder
		Motion.play(chevron, "Indicator", { Rotation = 180 })
		if GuiService.SelectedObject ~= nil and selectedRow then
			GuiService.SelectedObject = selectedRow
		end
	end

	Interact.attach(root, {
		hover = function(v)
			root.BackgroundColor3 = if v then Theme.Color.CardHover else Theme.Color.Card
		end,
		focus = function(v)
			focusRing.Enabled = v
		end,
	})
	root.Activated:Connect(function()
		if popover then
			self:close()
		else
			open()
		end
	end)
	root.Destroying:Connect(function()
		self:close()
	end)

	function self:get(): string
		return current
	end

	function self:set(value: string)
		current = value
		label.Text = labelFor(value)
	end

	return self
end

return Dropdown
