--!nonstrict
-- The rooms to choose from (Config/Environments order) as picture tiles; the chosen one has
-- a gold rim and a tick. Used on Create a room and Manage server.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Interact = require(script.Parent.Parent.Core.Interact)

export type Props = {
	selected: string,
	height: number, -- of one tile
	layoutOrder: number?,
}

export type MapTiles = {
	Instance: Frame,
	Changed: Signal.Signal<string>, -- fired only by user input
	get: (self: MapTiles) -> string,
	set: (self: MapTiles, id: string) -> (), -- does not fire Changed
	setTag: (self: MapTiles, id: string?, text: string?) -> (), -- a small label on one tile
	setDisabled: (self: MapTiles, disabled: boolean) -> (),
}

local MapTiles = {}

local GAP = Theme.Space.S

function MapTiles.new(props: Props): MapTiles
	local count = #Environments.order
	local selected = props.selected
	local disabled = false
	local changed = Signal.new() :: Signal.Signal<string>
	local tiles: { [string]: { rim: UIStroke, tick: ImageLabel, tag: TextLabel, focused: boolean } } = {}

	local root: Frame = Create("Frame", {
		Name = "Maps",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, props.height),
		LayoutOrder = props.layoutOrder or 0,
		Children = { Style.list(Enum.FillDirection.Horizontal, GAP) },
	})

	local function render()
		for id, tile in tiles do
			local on = id == selected
			tile.tick.Visible = on
			tile.rim.Color = if tile.focused
				then Color3.new(1, 1, 1)
				elseif on then Theme.Color.Gold
				else Theme.Color.Rim
			tile.rim.Thickness = if on or tile.focused then Theme.Size.RimWidth + 1 else Theme.Size.RimWidth
		end
	end

	for i, id in Environments.order do
		local env = Environments.byId[id]
		local rim = Chunky.rim()
		local tick = Style.icon("circle-check", 24, Theme.Color.GoldBright, {
			Name = "Tick",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -6, 0, 6),
			ZIndex = 4,
		})
		local tag = Style.text("Label", "", {
			Name = "Tag",
			BackgroundTransparency = 0,
			BackgroundColor3 = Theme.Color.Purple,
			TextColor3 = Color3.new(1, 1, 1),
			Position = UDim2.fromOffset(6, 6),
			ZIndex = 4,
			Visible = false,
			Children = { Style.corner(Theme.Radius.Pill), Style.padding(3, 7) },
		})
		local tile: ImageButton = Create("ImageButton", {
			Name = id,
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Color.PurpleDeep,
			Image = if env.picture ~= 0 then `rbxassetid://{env.picture}` else "",
			ScaleType = Enum.ScaleType.Crop,
			Size = UDim2.new(1 / count, -GAP * (count - 1) / count, 1, 0),
			LayoutOrder = i,
			Children = {
				Style.corner(Theme.Radius.Card),
				Chunky.outline(2),
				rim,
				Create("Frame", {
					Name = "Shade",
					BackgroundColor3 = Theme.Color.Base,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 2,
					Children = {
						Style.corner(Theme.Radius.Card),
						Create("UIGradient", {
							Rotation = 90,
							Transparency = NumberSequence.new({
								NumberSequenceKeypoint.new(0, 1),
								NumberSequenceKeypoint.new(0.4, 0.9),
								NumberSequenceKeypoint.new(1, 0.1),
							}),
						}),
					},
				}),
				Style.text("BodyStrong", env.displayName, {
					Name = "Title",
					AnchorPoint = Vector2.new(0, 1),
					Position = UDim2.new(0, 8, 1, -5),
					Size = UDim2.new(1, -16, 0, 18),
					AutomaticSize = Enum.AutomaticSize.None,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextXAlignment = Enum.TextXAlignment.Left,
					ZIndex = 3,
					Children = { Chunky.ink() },
				}),
				tick,
				tag,
			},
			Parent = root,
		})
		tiles[id] = { rim = rim, tick = tick, tag = tag, focused = false }
		Interact.attach(tile, {
			focus = function(v)
				tiles[id].focused = v
				render()
			end,
		})
		tile.Activated:Connect(function()
			if disabled or id == selected then
				return
			end
			selected = id
			render()
			changed:Fire(id)
		end)
	end
	render()

	local self = { Instance = root, Changed = changed } :: MapTiles

	function self:get(): string
		return selected
	end

	function self:set(id: string)
		selected = id
		render()
	end

	function self:setTag(id: string?, text: string?)
		for tileId, tile in tiles do
			tile.tag.Visible = text ~= nil and tileId == id
			tile.tag.Text = text or ""
		end
	end

	function self:setDisabled(value: boolean)
		disabled = value
	end

	return self
end

return MapTiles
