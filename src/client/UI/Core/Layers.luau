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
		TopBar = makeLayer("HR_TopBar", 27, Enum.ScreenInsets.None, true),
		Main = makeLayer("HR_Main", 20, Enum.ScreenInsets.CoreUISafeInsets, false),
		Dim = makeLayer("HR_Dim", 24, Enum.ScreenInsets.None, true),
		Panels = makeLayer("HR_Panels", 25, Enum.ScreenInsets.DeviceSafeInsets, true),
		Overlay = makeLayer("HR_Overlay", 30, Enum.ScreenInsets.DeviceSafeInsets, true),
	}

	local function rescale()
		Layers.Scale:set(Viewport.BaseScale:get() * userScale())
	end
	Viewport.BaseScale.Changed:Connect(rescale)
	player:GetAttributeChangedSignal("HR_UiScale"):Connect(rescale)
	rescale()

	for _, gui in { set.TopBar, set.Main, set.Dim, set.Panels, set.Overlay } do
		gui.Parent = playerGui
	end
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
function Layers.applyScale(object: GuiObject, cap: number?): UIScale
	local uiScale: UIScale = Create("UIScale", { Name = "LayerScale", Parent = object })
	local function update(value: number)
		uiScale.Scale = if cap then math.min(cap, value) else value
	end
	local disconnect = Layers.Scale:observe(update)
	object.Destroying:Connect(disconnect)
	return uiScale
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
