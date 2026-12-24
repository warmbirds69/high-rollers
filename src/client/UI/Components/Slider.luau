--!nonstrict
-- Horizontal 0..1 slider: track, gold fill, round knob. Drag or click anywhere on it.
-- Changed fires while dragging; the value is clamped and rounded to whole percent.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Style = require(script.Parent.Parent.Core.Style)

export type Slider = {
	Instance: Frame,
	Changed: Signal.Signal<number>,
	set: (self: Slider, value: number) -> (),
	get: (self: Slider) -> number,
}

local Slider = {}

function Slider.new(props: { value: number, width: UDim?, layoutOrder: number? }): Slider
	local changed = Signal.new() :: Signal.Signal<number>
	local value = math.clamp(props.value, 0, 1)

	local fill: Frame = Create("Frame", {
		Name = "Fill",
		BackgroundColor3 = Theme.Color.GoldBright,
		Size = UDim2.fromScale(value, 1),
		Children = { Style.corner(4), Chunky.bevel() },
	})
	local knob: Frame = Create("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(value, 0.5),
		Size = UDim2.fromOffset(14, 22),
		BackgroundColor3 = Theme.Color.Text,
		ZIndex = 2,
		Children = { Style.corner(4), Chunky.outline(2), Chunky.grade() },
	})
	local track: Frame = Create("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(1, 0, 0, 12),
		BackgroundColor3 = Theme.Color.CardRaised,
		Children = { Style.corner(4), Chunky.outline(2), fill, knob },
	})
	local hit: TextButton = Create("TextButton", {
		Name = "Hit",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	})
	local root: Frame = Create("Frame", {
		Name = "Slider",
		BackgroundTransparency = 1,
		Size = UDim2.new(props.width or UDim.new(1, 0), UDim.new(0, 24)),
		LayoutOrder = props.layoutOrder or 0,
		Children = { track, hit },
	})

	local function show(v: number)
		fill.Size = UDim2.fromScale(v, 1)
		knob.Position = UDim2.fromScale(v, 0.5)
	end

	local function fromX(x: number)
		local width = track.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local v = math.floor(math.clamp((x - track.AbsolutePosition.X) / width, 0, 1) * 100 + 0.5) / 100
		if v ~= value then
			value = v
			show(v)
			changed:Fire(v)
		end
	end

	local dragging = false
	hit.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = true
			fromX(input.Position.X)
		end
	end)
	local moved = UserInputService.InputChanged:Connect(function(input)
		if
			dragging
			and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			fromX(input.Position.X)
		end
	end)
	local ended = UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = false
		end
	end)
	root.Destroying:Connect(function()
		moved:Disconnect()
		ended:Disconnect()
	end)

	local self = { Instance = root, Changed = changed } :: Slider
	function self:set(v: number)
		value = math.clamp(v, 0, 1)
		show(value)
	end
	function self:get(): number
		return value
	end
	return self
end

return Slider
