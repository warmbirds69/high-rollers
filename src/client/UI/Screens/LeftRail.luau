--!nonstrict
-- Vertical rail of chunky labelled tiles under the top bar (the references' left rail).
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
	add: (
		self: LeftRail,
		id: string,
		art: string,
		label: string,
		tooltip: string,
		order: number,
		feature: boolean? -- bigger and brighter than the rest
	) -> IconButton.IconButton,
	remove: (self: LeftRail, id: string) -> (),
}

local LeftRail = {}

-- The scoreboards (BluffBoard, BallHud) start 78px in, or 64 on a phone.
local TILE = 56
local FEATURE_TILE = 66

function LeftRail.new(): LeftRail
	local root: Frame = Create("Frame", {
		Name = "LeftRail",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(TILE, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 10),
		},
		Parent = Layers.get().Main,
	})
	-- Emotes add tiles: on a short screen they shrink so the last one stays on it.
	Layers.applyScale(root, nil, function(screen)
		return Vector2.new(math.huge, screen.Y - Theme.Space.L * 2)
	end)
	local function place()
		root.Position = UDim2.fromOffset(Theme.Space.S - Layers.Edge:get().X, Theme.Space.L)
	end
	Layers.Edge.Changed:Connect(place)
	place()

	local buttons: { [string]: IconButton.IconButton } = {}

	local self = { Instance = root } :: LeftRail

	function self:add(
		id: string,
		art: string,
		label: string,
		tooltip: string,
		order: number,
		feature: boolean?
	): IconButton.IconButton
		assert(not buttons[id], `rail button {id} already exists`)
		local button = IconButton.new({
			icon = "star",
			art = art,
			label = label,
			accessibleName = id,
			size = if feature then FEATURE_TILE else TILE,
			variant = if feature then "feature" else "surface",
			layoutOrder = order,
		})
		Tooltip.attach(button.Instance, tooltip, "right")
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
