--!nonstrict
-- Hover / focus hint attached to any GuiObject. Appears below the target (or to its
-- right, for stacked buttons) in its layer's
-- popover container. Touch users see it on long-press via the same focus path.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)

local Tooltip = {}

export type Handle = { setText: (self: Handle, text: string) -> () }

function Tooltip.attach(target: GuiObject, text: string, side: ("below" | "right")?): Handle
	local current = text
	local shown: Frame? = nil

	local function hide()
		if shown then
			shown:Destroy()
			shown = nil
		end
	end

	local function show()
		hide()
		local container = Layers.popoverRootFor(target)
		if not container then
			return
		end
		local position = Layers.positionIn(container, target)
		local gap = 8 * Layers.Scale:get()
		local offset = if side == "right"
			then Vector2.new(target.AbsoluteSize.X + gap, 0)
			else Vector2.new(0, target.AbsoluteSize.Y + gap)
		shown = Create("Frame", {
			Name = "Tooltip",
			BackgroundColor3 = Theme.Color.Base,
			BackgroundTransparency = 0.05,
			Position = UDim2.fromOffset(position.X + offset.X, position.Y + offset.Y),
			Size = UDim2.fromOffset(0, 30),
			AutomaticSize = Enum.AutomaticSize.X,
			ZIndex = 10,
			Children = {
				Style.corner(8),
				Chunky.outline(2),
				Chunky.rim(Theme.Color.Gold, 0.3, 1),
				Style.padding(0, 10),
				Style.text("Meta", current, {
					TextColor3 = Theme.Color.Text,
					Size = UDim2.fromScale(0, 1),
					AutomaticSize = Enum.AutomaticSize.X,
					ZIndex = 10,
				}),
			},
			Parent = container,
		})
		Layers.applyScale(shown :: Frame)
	end

	target.MouseEnter:Connect(show)
	target.MouseLeave:Connect(hide)
	target.SelectionGained:Connect(show)
	target.SelectionLost:Connect(hide)
	target.Destroying:Connect(hide)

	local handle = {} :: Handle
	function handle:setText(newText: string)
		current = newText
		if shown then
			show()
		end
	end
	return handle
end

return Tooltip
