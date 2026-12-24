--!strict
-- Tracks the screen size and exposes a breakpoint plus a base UI scale.
--   desktop: width >= 1200   tablet: width >= 760   phone: smaller
-- Phones in landscape are short, so height counts too. Everything is much smaller on a phone
-- (ayds asked twice); Style.text keeps small print readable there.
-- Screens that don't fit change their layout with Viewport.isPhone() or shrink to a limit
-- (Layers.applyScale).

local Workspace = game:GetService("Workspace")

local Value = require(script.Parent.Value)

export type Breakpoint = "desktop" | "tablet" | "phone"

local PHONE_SCALE = 0.68

local Viewport = {}

Viewport.Size = Value.new(Vector2.new(1920, 1080))
Viewport.Breakpoint = Value.new("desktop" :: Breakpoint)
Viewport.BaseScale = Value.new(1)

function Viewport.classify(size: Vector2): (Breakpoint, number)
	local breakpoint: Breakpoint
	if size.X >= 1200 and size.Y >= 640 then
		breakpoint = "desktop"
	elseif size.X >= 760 and size.Y >= 480 then
		breakpoint = "tablet"
	else
		breakpoint = "phone"
	end
	local scale = if breakpoint == "desktop" then 1 elseif breakpoint == "tablet" then 0.9 else PHONE_SCALE
	return breakpoint, scale
end

function Viewport.isPhone(): boolean
	return Viewport.Breakpoint:get() == "phone"
end

local started = false

function Viewport.start()
	if started then
		return
	end
	started = true
	local cameraConn: RBXScriptConnection? = nil
	local function update()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local size = camera.ViewportSize
		local breakpoint, scale = Viewport.classify(size)
		Viewport.Breakpoint:set(breakpoint)
		Viewport.BaseScale:set(scale)
		Viewport.Size:set(size) -- last, so anything fitting itself to it sees the new breakpoint
	end
	local function bindCamera()
		if cameraConn then
			cameraConn:Disconnect()
		end
		local camera = Workspace.CurrentCamera
		if camera then
			cameraConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
		end
		update()
	end
	Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(bindCamera)
	bindCamera()
end

return Viewport
