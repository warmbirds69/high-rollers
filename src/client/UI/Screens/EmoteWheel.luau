--!nonstrict
-- The Emote Wheel, free for everyone: one round wheel cut into slices, an emote in each,
-- opened with G or the Emotes button on the left rail. Pointing at a slice lights it up and
-- turns the pointer on the hub; clicking or tapping it plays the emote for the whole room and
-- closes the wheel. The hub, or anywhere outside, closes it. Nothing here is random.

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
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
local HUB = 0.15 -- the sizes below are shares of the wheel's width
local KNOB = 0.085
local ICON_AT = 0.355 -- how far from the middle the emotes sit
local ICON = 0.2
local SPOKE_FROM, SPOKE_TO = HUB / 2, 0.475
local GROW = 1.25 -- the emote you point at

local CENTRE = Vector2.new(0.5, 0.5)

local root: Frame? = nil
local catcher: TextButton? = nil
local select: (number?) -> () = function() end
local firstSlice: GuiObject? = nil

-- Angles are degrees clockwise from straight up.
local function spot(angle: number, distance: number): UDim2
	local a = math.rad(angle)
	return UDim2.fromScale(0.5 + math.sin(a) * distance, 0.5 - math.cos(a) * distance)
end

-- Hides one half of what it sits in.
local function halfMask(): UIGradient
	return Create("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.499, 1),
			NumberSequenceKeypoint.new(0.501, 0),
			NumberSequenceKeypoint.new(1, 0),
		}),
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
	local disc: TextButton = Create("TextButton", {
		Name = "Disc",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.12,
		Size = UDim2.fromScale(1, 1),
		Parent = wheel,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Create("UIGradient", {
				Color = ColorSequence.new(Theme.Color.PurpleDeep, Theme.Color.Base),
				Rotation = 90,
			}),
		},
	})

	-- The lit slice: a full disc with two halves masked off, which leaves the slice between them.
	local maskA, maskB = halfMask(), halfMask()
	local lit: CanvasGroup = Create("CanvasGroup", {
		Name = "Lit",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		ZIndex = 2,
		Parent = wheel,
		Children = {
			maskA,
			Create("Frame", {
				BackgroundColor3 = Theme.Color.PurpleBright,
				Size = UDim2.fromScale(1, 1),
				Children = { Style.corner(Theme.Radius.Pill), maskB },
			}),
		},
	})

	for i in items do
		local angle = (i - 0.5) * step
		Create("Frame", {
			Name = "Spoke",
			AnchorPoint = CENTRE,
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Position = spot(angle, (SPOKE_FROM + SPOKE_TO) / 2),
			Rotation = angle,
			Size = UDim2.new(0, 4, SPOKE_TO - SPOKE_FROM, 0),
			ZIndex = 3,
			Parent = wheel,
			Children = { Style.corner(Theme.Radius.Pill) },
		})
	end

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
			Parent = wheel,
			Children = {
				scale,
				Style.text("Heading", item.symbol or "?", {
					AnchorPoint = CENTRE,
					Position = UDim2.fromScale(0.5, 0.5),
					TextSize = 54,
				}),
			},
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

	Create("Frame", {
		Name = "Hub",
		AnchorPoint = CENTRE,
		BackgroundColor3 = Theme.Color.Outline,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(HUB, HUB),
		ZIndex = 5,
		Parent = wheel,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 4 }),
		},
	})
	local knob: Frame = Create("Frame", {
		Name = "Pointer",
		AnchorPoint = CENTRE,
		BackgroundColor3 = Color3.new(1, 1, 1),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(KNOB, KNOB),
		ZIndex = 6,
		Parent = wheel,
		Children = { Style.corner(Theme.Radius.Pill), Chunky.outline() },
	})

	select = function(index: number?)
		if index == selected then
			return
		end
		if selected then
			Motion.play(scales[selected], "Hover", { Scale = 1 })
		end
		selected = index
		lit.Visible = index ~= nil
		knob.Position = UDim2.fromScale(0.5, 0.5)
		if index then
			local angle = (index - 1) * step
			-- A gradient at rotation 0 keeps the right-hand half.
			maskA.Rotation = angle - step / 2
			maskB.Rotation = angle + step / 2 - 180
			knob.Position = spot(angle, HUB / 2)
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
		if UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = firstSlice
		end
	end
end

return EmoteWheel
