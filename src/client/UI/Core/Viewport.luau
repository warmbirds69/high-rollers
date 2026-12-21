--!strict
-- Tracks the screen size and exposes a breakpoint plus a base UI scale.
--   desktop: width >= 1200   tablet: width >= 760   phone: smaller
-- Phones in landscape are short, so height also pulls the scale down.

local Workspace = game:GetService("Workspace")

local Value = require(script.Parent.Value)

export type Breakpoint = "desktop" | "tablet" | "phone"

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
	local scale = if breakpoint == "desktop" then 1 elseif breakpoint == "tablet" then 0.9 else 0.78
	return breakpoint, scale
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
		Viewport.Size:set(size)
		local breakpoint, scale = Viewport.classify(size)
		Viewport.Breakpoint:set(breakpoint)
		Viewport.BaseScale:set(scale)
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
