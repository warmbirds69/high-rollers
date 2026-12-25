--!nonstrict
-- The Emote Wheel, free for everyone: one round wheel cut into slices, an emote in each,
-- opened with G or the Emotes button on the left rail. Pointing at a slice lights it up, turns
-- the pointer on the hub and names the emote there; clicking or tapping it plays the emote for
-- the whole room and closes the wheel. The hub, or anywhere outside, closes it. Nothing here is
-- random. The wheel, its slices and the emotes are pictures from tools/icon-atlas/build-wheel.cjs,
-- drawn for eight emotes.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Assets = require(ReplicatedStorage.Shared.Config.Assets)
local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)

local EmoteWheel = {}

local SIZE = 460
local SCREEN_SHARE = 0.66 -- of the screen's height, at most: the room stays in view around it
local HUB = 0.27 -- the sizes below are shares of the wheel's width
local ICON_AT = 0.305 -- how far from the middle the emotes sit
local ICON = 0.184
local POINTER_AT, POINTER = 0.125, 0.1
local GROW = 1.2 -- the emote you point at
local OPEN_FROM = 0.85 -- the wheel grows from this when it opens

local WHEEL = `rbxassetid://{Assets.EmoteWheel}`
local ART = `rbxassetid://{Assets.EmoteArt}`
-- Where things are in the art picture. The lit slice's box has the wheel's middle at its
-- bottom centre and is half as wide as the wheel.
local LIT = Rect.new(0, 512, 512, 1024)
local POINTER_RECT = Rect.new(512, 512, 640, 640)
local CELL = 256
local CELLS = {
	reaction_confetti = Vector2.new(0, 0),
	reaction_applause = Vector2.new(1, 0),
	reaction_hearts = Vector2.new(2, 0),
	reaction_sick = Vector2.new(3, 0),
	reaction_laugh = Vector2.new(0, 1),
	reaction_shock = Vector2.new(1, 1),
	reaction_fire = Vector2.new(2, 1),
	reaction_crown = Vector2.new(3, 1),
}

local CENTRE = Vector2.new(0.5, 0.5)

local root: Frame? = nil
local catcher: TextButton? = nil
local select: (number?) -> () = function() end
local firstSlice: GuiObject? = nil
local pop: UIScale? = nil

-- Angles are degrees clockwise from straight up.
local function spot(angle: number, distance: number): UDim2
	local a = math.rad(angle)
	return UDim2.fromScale(0.5 + math.sin(a) * distance, 0.5 - math.cos(a) * distance)
end

local function art(rect: Rect, props: Create.Props): ImageLabel
	local image: ImageLabel = Create("ImageLabel", {
		AnchorPoint = CENTRE,
		BackgroundTransparency = 1,
		Image = ART,
		ImageRectOffset = rect.Min,
		ImageRectSize = Vector2.new(rect.Width, rect.Height),
	})
	for key, value in props do
		(image :: any)[key] = value
	end
	return image
end

-- Fetches the pictures, so the wheel is never empty the first time it opens. Yields.
function EmoteWheel.preload()
	ContentProvider:PreloadAsync({
		Create("ImageLabel", { Image = WHEEL }),
		Create("ImageLabel", { Image = ART }),
	})
end

function EmoteWheel.isOpen(): boolean
	return root ~= nil and root.Visible
end

function EmoteWheel.close()
	if root and catcher then
		root.Visible = false
		catcher.Visible = false
		select(nil)
		local focused = GuiService.SelectedObject
		if focused and focused:IsDescendantOf(root) then
			GuiService.SelectedObject = nil
		end
	end
end

local function build(play: (item: any) -> ())
	local layer = Layers.get().Main
	local items = SessionShop.wheel()
	local step = 360 / #items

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

	local wheel: Frame = Create("Frame", {
		Name = "EmoteWheel",
		BackgroundTransparency = 1,
		AnchorPoint = CENTRE,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(SIZE, SIZE),
		ZIndex = 41,
		Visible = false,
		Parent = layer,
	})
	-- The opening pop has its own scale: Layers.applyScale owns the wheel's.
	local popScale: UIScale = Create("UIScale", {})
	local disc: ImageButton = Create("ImageButton", {
		Name = "Disc",
		AutoButtonColor = false,
		Selectable = false,
		AnchorPoint = CENTRE,
		BackgroundTransparency = 1,
		Image = WHEEL,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Parent = wheel,
		Children = { popScale },
	})
	local lit = art(LIT, {
		Name = "Lit",
		Size = UDim2.fromScale(0.5, 0.5),
		Visible = false,
		ZIndex = 2,
		Parent = disc,
	})

	local scales: { UIScale } = {}
	local selected: number? = nil
	local function pick(i: number)
		EmoteWheel.close()
		play(items[i])
	end
	for i, item in items do
		local scale: UIScale = Create("UIScale", {})
		scales[i] = scale
		-- A button of its own so a gamepad can move between the emotes.
		local button: TextButton = Create("TextButton", {
			Name = item.id,
			Text = "",
			AnchorPoint = CENTRE,
			BackgroundTransparency = 1,
			Position = spot((i - 1) * step, ICON_AT),
			Size = UDim2.fromScale(ICON, ICON),
			ZIndex = 4,
			Parent = disc,
			Children = { scale },
		})
		local cell = CELLS[item.id] * CELL
		art(Rect.new(cell, cell + Vector2.one * CELL), {
			Name = "Emote",
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			Parent = button,
		})
		Interact.attach(button, {
			focus = function(on: boolean)
				if on then
					select(i)
				end
			end,
		})
		button.Activated:Connect(function()
			pick(i)
		end)
		if i == 1 then
			firstSlice = button
		end
	end

	local pointer = art(POINTER_RECT, {
		Name = "Pointer",
		Size = UDim2.fromScale(POINTER, POINTER),
		Visible = false,
		ZIndex = 5,
		Parent = disc,
	})
	-- In the hub: a cross while nothing is lit, and then the emote's name.
	local cross = Style.art("close", 44, {
		Name = "Close",
		AnchorPoint = CENTRE,
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 5,
		Parent = disc,
	})
	local name = Style.text("Heading", "", {
		Name = "EmoteName",
		AnchorPoint = CENTRE,
		Position = UDim2.fromScale(0.5, 0.5),
		TextColor3 = Theme.Color.GoldSoft,
		TextSize = 17,
		TextXAlignment = Enum.TextXAlignment.Center,
		ZIndex = 6,
		Parent = disc,
	})
	Chunky.ink(name)

	select = function(index: number?)
		if index == selected then
			return
		end
		if selected then
			Motion.play(scales[selected], "Hover", { Scale = 1 })
		end
		selected = index
		lit.Visible = index ~= nil
		pointer.Visible = index ~= nil
		cross.Visible = index == nil
		name.Text = if index then (string.gsub(items[index].name, " ", "\n")) else ""
		if index then
			local angle = (index - 1) * step
			lit.Position = spot(angle, 0.25)
			lit.Rotation = angle
			pointer.Position = spot(angle, POINTER_AT)
			pointer.Rotation = angle
			Motion.play(scales[index], "Hover", { Scale = GROW })
		end
	end

	-- Which slice a screen position is over; "outside" past the rim, nil on the hub.
	local function sliceAt(position: Vector3): (number | "outside")?
		local offset = Vector2.new(position.X, position.Y) - disc.AbsolutePosition - disc.AbsoluteSize / 2
		local distance = offset.Magnitude / disc.AbsoluteSize.X
		if distance > 0.5 then
			return "outside"
		elseif distance < HUB / 2 then
			return nil
		end
		local angle = math.deg(math.atan2(offset.X, -offset.Y)) % 360
		return math.floor(angle / step + 0.5) % #items + 1
	end
	local function point(input: InputObject)
		local kind = input.UserInputType
		if
			EmoteWheel.isOpen()
			and (kind == Enum.UserInputType.MouseMovement or kind == Enum.UserInputType.Touch)
		then
			local slice = sliceAt(input.Position)
			select(if type(slice) == "number" then slice else nil)
		end
	end
	UserInputService.InputBegan:Connect(point)
	UserInputService.InputChanged:Connect(point)
	disc.Activated:Connect(function(input: InputObject)
		local slice = sliceAt(input.Position)
		if type(slice) == "number" then
			pick(slice)
		else
			EmoteWheel.close()
		end
	end)

	Layers.applyScale(wheel, nil, function(screen)
		local most = math.min(screen.X - 24, screen.Y * SCREEN_SHARE)
		return Vector2.new(most, most)
	end)
	catcher = behind
	root = wheel
	pop = popScale
end

function EmoteWheel.toggle(play: (item: any) -> ())
	if not root then
		build(play)
	end
	if EmoteWheel.isOpen() then
		EmoteWheel.close()
	elseif root and catcher and pop then
		root.Visible = true
		catcher.Visible = true
		pop.Scale = OPEN_FROM
		Motion.play(pop, "Panel", { Scale = 1 })
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = firstSlice
		end
	end
end

return EmoteWheel
