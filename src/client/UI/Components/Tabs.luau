--!nonstrict
-- Segmented tabs with a sliding purple tile behind the selected one (replaces the blue tab in the references).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Motion = require(script.Parent.Parent.Core.Motion)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local NewBadge = require(script.Parent.NewBadge)
local Interact = require(script.Parent.Parent.Core.Interact)

export type TabSpec = { id: string, label: string }

export type Tabs = {
	Instance: Frame,
	Changed: Signal.Signal<string>,
	select: (self: Tabs, id: string) -> (),
	getSelected: (self: Tabs) -> string,
	setNew: (self: Tabs, id: string, on: boolean) -> (), -- a red NEW tag on that tab
}

local Tabs = {}

function Tabs.new(specs: { TabSpec }, selected: string?, layoutOrder: number?): Tabs
	assert(#specs > 0, "Tabs need at least one tab")
	local current = selected or specs[1].id
	local changed = Signal.new() :: Signal.Signal<string>
	local count = #specs

	local indicator: Frame = Create("Frame", {
		Name = "Indicator",
		BackgroundColor3 = Theme.Color.PurpleBright,
		Size = UDim2.new(1 / count, -10, 1, -10),
		Position = UDim2.fromOffset(5, 5),
		Children = { Style.corner(Theme.Radius.Control - 2) },
	})
	Chunky.dress(indicator, Theme.Color.PurpleSoft)

	local root: Frame = Create("Frame", {
		Name = "Tabs",
		BackgroundColor3 = Theme.Color.Base,
		Size = UDim2.new(1, 0, 0, Theme.Size.ControlHeight + 6),
		LayoutOrder = layoutOrder or 0,
		Children = { Style.corner(Theme.Radius.Control), Chunky.outline(), Chunky.rim(), indicator },
	})

	local labels: { [string]: TextLabel } = {}
	local indexOf: { [string]: number } = {}

	for i, spec in specs do
		indexOf[spec.id] = i
		local label = Style.text("Button", spec.label, {
			AutomaticSize = Enum.AutomaticSize.None,
			Size = UDim2.fromScale(1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		Chunky.ink(label)
		labels[spec.id] = label
		local focusRing = Style.stroke(Theme.Color.Gold, Theme.Size.FocusStrokeWidth)
		focusRing.Enabled = false
		local button: TextButton = Create("TextButton", {
			Name = `Tab_{spec.id}`,
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.new(1 / count, 0, 1, 0),
			Position = UDim2.fromScale((i - 1) / count, 0),
			ZIndex = 2,
			Children = { Style.corner(Theme.Radius.Control), focusRing, label },
			Parent = root,
		})
		Interact.attach(button, {
			hover = function(v)
				if spec.id ~= current then
					label.TextColor3 = if v then Theme.Color.Text else Theme.Color.TextMuted
				end
			end,
			focus = function(v)
				focusRing.Enabled = v
			end,
		})
	end

	local self = { Instance = root, Changed = changed } :: Tabs

	local function render(animate: boolean)
		for id, label in labels do
			label.TextColor3 = if id == current then Theme.Color.Text else Theme.Color.TextMuted
		end
		local index = indexOf[current]
		local goal = { Position = UDim2.new((index - 1) / count, 5, 0, 5) }
		if animate then
			Motion.play(indicator, "Indicator", goal)
		else
			indicator.Position = goal.Position
		end
	end

	function self:select(id: string)
		assert(indexOf[id], `unknown tab {id}`)
		if id == current then
			return
		end
		current = id
		render(true)
		changed:Fire(id)
	end

	function self:getSelected(): string
		return current
	end

	function self:setNew(id: string, on: boolean)
		local button = root:FindFirstChild(`Tab_{id}`)
		local badge = button and button:FindFirstChild("New")
		if badge and not on then
			badge:Destroy()
		elseif button and on and not badge then
			NewBadge.new(11, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -4, 0, 2),
				ZIndex = 3,
				Parent = button,
			})
		end
	end

	-- Wire clicks now that select exists.
	for _, spec in specs do
		local button = root:FindFirstChild(`Tab_{spec.id}`) :: TextButton
		button.Activated:Connect(function()
			self:select(spec.id)
		end)
	end

	render(false)
	return self
end

return Tabs
