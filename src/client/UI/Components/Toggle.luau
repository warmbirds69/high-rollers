--!nonstrict
-- On/off switch. Purple track when on (purple = state), charcoal when off.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Interact = require(script.Parent.Parent.Core.Interact)

export type Toggle = {
	Instance: TextButton,
	Changed: Signal.Signal<boolean>, -- fired only by user input
	get: (self: Toggle) -> boolean,
	set: (self: Toggle, value: boolean) -> (), -- does not fire Changed
	setDisabled: (self: Toggle, disabled: boolean) -> (),
}

local WIDTH, HEIGHT, KNOB = 52, 28, 20

local Toggle = {}

function Toggle.new(initial: boolean, layoutOrder: number?): Toggle
	local value = initial
	local disabled = false
	local changed = Signal.new() :: Signal.Signal<boolean>

	local knob: Frame = Create("Frame", {
		Name = "Knob",
		BackgroundColor3 = Color3.new(1, 1, 1),
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(KNOB, KNOB),
		Children = { Style.corner(6), Chunky.outline(2), Chunky.grade() },
	})
	local focusRing = Style.stroke(Theme.Color.Gold, Theme.Size.FocusStrokeWidth)
	focusRing.Enabled = false

	local root: TextButton = Create("TextButton", {
		Name = "Toggle",
		Text = "",
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		LayoutOrder = layoutOrder or 0,
		Children = { Style.corner(9), Chunky.outline(), Chunky.bevel(), focusRing, knob },
	})

	local function render(animate: boolean)
		local goalsTrack =
			{ BackgroundColor3 = if value then Theme.Color.PurpleBright else Theme.Color.CardRaised }
		local x = if value then WIDTH - KNOB - 4 else 4
		local goalsKnob = { Position = UDim2.new(0, x, 0.5, 0) }
		if animate then
			Motion.play(root, "Indicator", goalsTrack)
			Motion.play(knob, "Indicator", goalsKnob)
		else
			root.BackgroundColor3 = goalsTrack.BackgroundColor3
			knob.Position = goalsKnob.Position
		end
		root.BackgroundTransparency = if disabled then Theme.Transparency.Disabled else 0
		knob.BackgroundTransparency = if disabled then Theme.Transparency.Disabled else 0
	end

	Interact.attach(root, {
		focus = function(v)
			focusRing.Enabled = v
		end,
	})

	root.Activated:Connect(function()
		if disabled then
			return
		end
		value = not value
		render(true)
		changed:Fire(value)
	end)

	local self = { Instance = root, Changed = changed } :: Toggle

	function self:get(): boolean
		return value
	end

	function self:set(newValue: boolean)
		if newValue ~= value then
			value = newValue
			render(true)
		end
	end

	function self:setDisabled(v: boolean)
		disabled = v
		root.Active = not v
		render(false)
	end

	render(false)
	return self
end

return Toggle
