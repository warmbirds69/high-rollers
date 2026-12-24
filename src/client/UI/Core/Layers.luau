--!strict
-- The ScreenGuis every HIGH ROLLERS screen is built into.
--   TopBar  : sits in Roblox's top bar row, right of the Roblox buttons (drawn above Dim)
--   Main    : left rail and other docked UI (safe area)
--   Dim     : full-screen darkening behind an open panel
--   Panels  : the one open panel, centred on the whole screen
--   Overlay : toasts above everything
-- Every ScreenGui also holds a "Popovers" frame for dropdown lists and tooltips.
--
-- Scaling: ScreenGuis are never scaled (a scaled ScreenGui would shrink full-screen
-- frames toward the top-left). Instead each top-level element gets its own UIScale
-- through Layers.applyScale, driven by the viewport breakpoint and Interface Size.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")

local Create = require(script.Parent.Create)
local Viewport = require(script.Parent.Viewport)
local Value = require(script.Parent.Value)

local Layers = {}

export type LayerSet = {
	TopBar: ScreenGui,
	Main: ScreenGui,
	Dim: ScreenGui,
	Panels: ScreenGui,
	Overlay: ScreenGui,
}

-- Combined UI scale (viewport base scale x the player's Interface Size).
Layers.Scale = Value.new(1)

-- How many pixels a docked element may move outward past the Main layer's left (X) and right
-- (Y) side. Phones keep the same margin on both sides for the camera, though only one side
-- has it. 0 on everything else.
Layers.Edge = Value.new(Vector2.zero)
local EDGE_MARGIN = 10 -- left free on the side without the camera, for the rounded corners
local CAMERA = 50 -- how far the camera reaches in from the edge, at most

local created: LayerSet? = nil

local function userScale(): number
	local player = Players.LocalPlayer
	local value = player and player:GetAttribute("HR_UiScale")
	return if type(value) == "number" then value else 1
end

local function makeLayer(
	name: string,
	order: number,
	insets: Enum.ScreenInsets,
	ignoreInset: boolean
): ScreenGui
	return Create("ScreenGui", {
		Name = name,
		DisplayOrder = order,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = insets,
		IgnoreGuiInset = ignoreInset,
		Children = {
			Create("Frame", {
				Name = "Popovers",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 1000,
			}),
		},
	})
end

function Layers.get(): LayerSet
	if created then
		return created
	end
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local set: LayerSet = {
		-- Above Dim, like Roblox's own buttons, so an open panel never makes it look disabled.
		-- TopbarInset is measured inside the notch-safe area, so this layer has to be too.
		TopBar = makeLayer("HR_TopBar", 27, Enum.ScreenInsets.DeviceSafeInsets, true),
		Main = makeLayer("HR_Main", 20, Enum.ScreenInsets.CoreUISafeInsets, false),
		Dim = makeLayer("HR_Dim", 24, Enum.ScreenInsets.None, true),
		Panels = makeLayer("HR_Panels", 25, Enum.ScreenInsets.DeviceSafeInsets, true),
		Overlay = makeLayer("HR_Overlay", 30, Enum.ScreenInsets.DeviceSafeInsets, true),
	}

	-- Lets docked elements use Layers.Edge.
	set.Main.ClipToDeviceSafeArea = false

	local function rescale()
		Layers.Scale:set(Viewport.BaseScale:get() * userScale())
	end
	Viewport.BaseScale.Changed:Connect(rescale)

	local function measureEdge()
		if not Viewport.isPhone() then
			Layers.Edge:set(Vector2.zero)
			return
		end
		local left = set.Main.AbsolutePosition.X - set.Dim.AbsolutePosition.X
		local right = set.Dim.AbsoluteSize.X - set.Main.AbsoluteSize.X - left
		-- LandscapeLeft has the top of the phone, and so the camera, on the right.
		local orientation = playerGui.CurrentScreenOrientation
		local function room(inset: number, free: boolean): number
			return math.max(0, inset - (if free then EDGE_MARGIN else CAMERA))
		end
		Layers.Edge:set(
			Vector2.new(
				room(left, orientation == Enum.ScreenOrientation.LandscapeLeft),
				room(right, orientation == Enum.ScreenOrientation.LandscapeRight)
			)
		)
	end
	for _, gui in { set.Main, set.Dim } do
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(measureEdge)
		gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(measureEdge)
	end
	playerGui:GetPropertyChangedSignal("CurrentScreenOrientation"):Connect(measureEdge)
	Viewport.Breakpoint.Changed:Connect(measureEdge)
	player:GetAttributeChangedSignal("HR_UiScale"):Connect(rescale)
	rescale()

	for _, gui in { set.TopBar, set.Main, set.Dim, set.Panels, set.Overlay } do
		gui.Parent = playerGui
	end
	measureEdge()
	created = set
	return set
end

local topBarArea: Frame? = nil

-- A frame that exactly covers the free part of Roblox's top bar row (right of the
-- Roblox buttons), kept in sync with GuiService.TopbarInset as Roblox changes it.
function Layers.topBarArea(): Frame
	if topBarArea then
		return topBarArea
	end
	local area: Frame = Create("Frame", {
		Name = "TopBarArea",
		BackgroundTransparency = 1,
		Parent = Layers.get().TopBar,
	})
	local function update()
		local inset = GuiService.TopbarInset
		area.Position = UDim2.fromOffset(inset.Min.X, inset.Min.Y)
		area.Size = UDim2.fromOffset(inset.Width, inset.Height)
	end
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(update)
	update()
	topBarArea = area
	return area
end

-- Adds a UIScale to a top-level element that follows Layers.Scale.
-- The element scales around its AnchorPoint, so anchor it where it should stay put.
-- `cap` limits the scale (the top bar never grows past 1 because its row height is fixed).
-- `limit` gets the size of the element's ScreenGui and returns the most pixels the element
-- may take; it shrinks below the normal scale when it would be bigger. Also returns a
-- function that checks the limit again, for limits that depend on more than the screen.
function Layers.applyScale(
	object: GuiObject,
	cap: number?,
	limit: ((Vector2) -> Vector2)?
): (UIScale, () -> ())
	local uiScale: UIScale = Create("UIScale", { Name = "LayerScale", Parent = object })
	local function update()
		local value = Layers.Scale:get()
		if cap then
			value = math.min(cap, value)
		end
		local gui = object:FindFirstAncestorWhichIsA("ScreenGui")
		if limit and gui then
			local natural = object.AbsoluteSize / uiScale.Scale
			local most = limit(gui.AbsoluteSize)
			if natural.X > 0 and natural.Y > 0 then
				value = math.min(value, most.X / natural.X, most.Y / natural.Y)
			end
			value = math.max(value, 0.3)
			-- Text sizes round, so the natural size wobbles a little with the scale.
			if math.abs(value - uiScale.Scale) < 0.01 then
				return
			end
		end
		uiScale.Scale = value
	end
	update()
	local connections = { Layers.Scale.Changed:Connect(update) }
	if limit then
		-- The ScreenGui's own size: it settles later than the camera's.
		local gui = object:FindFirstAncestorWhichIsA("ScreenGui") or Layers.get().Main
		table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update) :: any)
		table.insert(connections, object:GetPropertyChangedSignal("AbsoluteSize"):Connect(update) :: any)
	end
	object.Destroying:Connect(function()
		for _, connection in connections do
			connection:Disconnect()
		end
	end)
	return uiScale, update
end

-- Finds the popover container of the ScreenGui that holds `object`.
function Layers.popoverRootFor(object: GuiObject): Frame?
	local gui = object:FindFirstAncestorWhichIsA("ScreenGui")
	if not gui then
		return nil
	end
	return gui:FindFirstChild("Popovers") :: Frame?
end

-- Pixel position of `object` inside `root`. Both live in the same ScreenGui,
-- so any top-bar inset applies to both and cancels out.
function Layers.positionIn(root: GuiObject, object: GuiObject): Vector2
	return object.AbsolutePosition - root.AbsolutePosition
end

-- Size of `object` in unscaled UI units (divide out the current UI scale).
function Layers.sizeOf(object: GuiObject): Vector2
	return object.AbsoluteSize / Layers.Scale:get()
end

return Layers
