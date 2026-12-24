--!nonstrict
-- The Emote Wheel (Robux shop pass): a ring of emotes you pick from, opened with G or the
-- Emotes button on the left rail. Picking one plays it for the whole room and closes the
-- ring; so does clicking anywhere else. Nothing here is random.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Interact = require(script.Parent.Parent.Core.Interact)

local EmoteWheel = {}

local SIZE = 340
local TILE = 84
local RADIUS = (SIZE - TILE) / 2

local root: Frame? = nil
local catcher: TextButton? = nil

local function tile(item, angle: number, pick: () -> ()): TextButton
	local rim = Chunky.rim()
	local button: TextButton = Create("TextButton", {
		Name = item.id,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Color.Card,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, math.sin(angle) * RADIUS, 0.5, -math.cos(angle) * RADIUS),
		Size = UDim2.fromOffset(TILE, TILE),
		Children = {
			Style.corner(Theme.Radius.Pill),
			Chunky.outline(),
			rim,
			Style.text("Heading", item.symbol or "?", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, 0, 0.5, -9),
				TextSize = 32,
			}),
			Style.text("Meta", item.name, {
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -11),
				TextColor3 = Theme.Color.Text,
			}),
		},
	})
	local function lit(on: boolean)
		rim.Color = if on then Theme.Color.Gold else Theme.Color.Rim
		button.BackgroundColor3 = if on then Theme.Color.PurpleDeep else Theme.Color.Card
	end
	Interact.attach(button, { hover = lit, focus = lit })
	button.Activated:Connect(pick)
	return button
end

function EmoteWheel.isOpen(): boolean
	return root ~= nil and root.Visible
end

function EmoteWheel.close()
	if root and catcher then
		root.Visible = false
		catcher.Visible = false
	end
end

local function build(play: (item: any) -> ())
	local layer = Layers.get().Main
	-- Closes the wheel, and keeps that click from also taking a sip or opening a card.
	local behind: TextButton = Create("TextButton", {
		Name = "EmoteWheelCatcher",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 40,
		Visible = false,
		Parent = layer,
	})
	behind.Activated:Connect(EmoteWheel.close)
	local ring: Frame = Create("Frame", {
		Name = "EmoteWheel",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SIZE, SIZE),
		ZIndex = 41,
		Visible = false,
		Parent = layer,
	})
	local items = SessionShop.wheel()
	for i, item in items do
		tile(item, (i - 1) / #items * math.pi * 2, function()
			EmoteWheel.close()
			play(item)
		end).Parent =
			ring
	end
	Layers.applyScale(ring, nil, function(screen)
		return Vector2.new(screen.X - 24, screen.Y - 24)
	end)
	catcher = behind
	root = ring
end

function EmoteWheel.toggle(play: (item: any) -> ())
	if not root then
		build(play)
	end
	if EmoteWheel.isOpen() then
		EmoteWheel.close()
	elseif root and catcher then
		root.Visible = true
		catcher.Visible = true
	end
end

return EmoteWheel
