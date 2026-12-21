--!nonstrict
-- Vertical rail of large icon buttons under the top bar (the references' left rail).
-- Features add their own buttons as they ship; with no buttons the rail is hidden.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local IconButton = require(script.Parent.Parent.Components.IconButton)
local Tooltip = require(script.Parent.Parent.Components.Tooltip)

export type LeftRail = {
	Instance: Frame,
	add: (self: LeftRail, id: string, icon: string, tooltip: string, order: number) -> IconButton.IconButton,
	remove: (self: LeftRail, id: string) -> (),
}

local LeftRail = {}

function LeftRail.new(): LeftRail
	local root: Frame = Create("Frame", {
		Name = "LeftRail",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(Theme.Space.S, Theme.Space.L),
		Size = UDim2.fromOffset(48, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = {
			Style.list(Enum.FillDirection.Vertical, Theme.Space.S),
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(root)

	local buttons: { [string]: IconButton.IconButton } = {}

	local self = { Instance = root } :: LeftRail

	function self:add(id: string, icon: string, tooltip: string, order: number): IconButton.IconButton
		assert(not buttons[id], `rail button {id} already exists`)
		local button = IconButton.new({ icon = icon, accessibleName = id, size = 48, layoutOrder = order })
		Tooltip.attach(button.Instance, tooltip)
		button.Instance.Parent = root
		buttons[id] = button
		root.Visible = true
		return button
	end

	function self:remove(id: string)
		local button = buttons[id]
		if button then
			button.Instance:Destroy()
			buttons[id] = nil
		end
		root.Visible = next(buttons) ~= nil
	end

	return self
end

return LeftRail
