--!nonstrict
-- Shows one panel at a time over the live 3D room, with a soft screen dim behind it.
-- The room stays visible: the dim is partial and panels are translucent.
-- Close paths: the panel's close button, clicking the dim (unless it has keepOpen), gamepad B.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Motion = require(script.Parent.Parent.Core.Motion)
local Layers = require(script.Parent.Parent.Core.Layers)
local Panel = require(script.Parent.Parent.Components.Panel)

local PanelHost = {}

-- Fired with the panel that opened, or nil when everything closed.
PanelHost.Changed = Signal.new() :: Signal.Signal<Panel.Panel?>

local current: Panel.Panel? = nil
local dim: TextButton? = nil
local attached: { [Panel.Panel]: boolean } = {}

local CLOSE_ACTION = "HR_ClosePanel"

local function getDim(): TextButton
	if dim then
		return dim
	end
	local button: TextButton = Create("TextButton", {
		Name = "ScreenDim",
		Text = "",
		AutoButtonColor = false,
		Selectable = false,
		BackgroundColor3 = Theme.Color.Base,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Parent = Layers.get().Dim,
	})
	button.Activated:Connect(function()
		if current and not current.keepOpen then
			PanelHost.hide()
		end
	end)
	dim = button
	return button
end

local function attach(panel: Panel.Panel)
	if attached[panel] then
		return
	end
	attached[panel] = true
	panel.Instance.Parent = Layers.get().Panels
	Layers.applyScale(panel.Instance, nil, function(screen)
		return Vector2.new(screen.X - 24, math.huge) -- Panel fits its own height
	end)
	panel.CloseRequested:Connect(function()
		if current == panel then
			PanelHost.hide()
		end
	end)
end

function PanelHost.current(): Panel.Panel?
	return current
end

function PanelHost.show(panel: Panel.Panel)
	attach(panel)
	if current == panel then
		return
	end
	if current then
		current:close()
	end
	current = panel
	local d = getDim()
	d.Visible = true
	Motion.play(d, "Fade", { BackgroundTransparency = Theme.Transparency.ScreenDim })
	panel:open()
	ContextActionService:BindAction(CLOSE_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			PanelHost.hide()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonB)
	-- Gamepad users land on the first selectable control in the panel.
	if GuiService.SelectedObject ~= nil then
		GuiService:Select(panel.Instance)
	end
	PanelHost.Changed:Fire(panel)
end

function PanelHost.hide()
	local panel = current
	if not panel then
		return
	end
	current = nil
	ContextActionService:UnbindAction(CLOSE_ACTION)
	panel:close()
	local d = getDim()
	local tween = Motion.play(d, "Fade", { BackgroundTransparency = 1 })
	local function finish()
		if current == nil then
			d.Visible = false
		end
	end
	if tween then
		tween.Completed:Once(finish)
	else
		finish()
	end
	if GuiService.SelectedObject ~= nil then
		GuiService.SelectedObject = nil
	end
	PanelHost.Changed:Fire(nil)
end

function PanelHost.toggle(panel: Panel.Panel)
	if current == panel then
		PanelHost.hide()
	else
		PanelHost.show(panel)
	end
end

return PanelHost
