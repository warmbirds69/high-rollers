--!strict
-- Builds the HIGH ROLLERS interface and wires screens together.
-- Each later milestone registers its own screens here (browser, chat, seat bar...).

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Viewport = require(script.Parent.Parent.UI.Core.Viewport)
local Layers = require(script.Parent.Parent.UI.Core.Layers)
local PanelHost = require(script.Parent.Parent.UI.Screens.PanelHost)
local TopBar = require(script.Parent.Parent.UI.Screens.TopBar)
local LeftRail = require(script.Parent.Parent.UI.Screens.LeftRail)
local SettingsPanel = require(script.Parent.Parent.UI.Screens.SettingsPanel)

local UIController = {}

function UIController.start()
	Viewport.start()
	Layers.get()

	local topBar = TopBar.new()
	local rail = LeftRail.new()
	local settings = SettingsPanel.new()

	topBar.MenuActivated:Connect(function()
		PanelHost.toggle(settings)
	end)
	PanelHost.Changed:Connect(function(panel)
		topBar:setMenuOpen(panel == settings)
	end)

	if RunService:IsStudio() then
		-- The gallery is a development tool; it is never built in live servers.
		local Gallery = require(script.Parent.Parent.UI.Gallery.Gallery)
		local gallery = Gallery.new()
		local galleryButton = rail:add("Gallery", "layout-grid", "UI Gallery (F8)", 100)
		galleryButton.Activated:Connect(function()
			PanelHost.toggle(gallery)
		end)
		PanelHost.Changed:Connect(function(panel)
			galleryButton:setVariant(if panel == gallery then "active" else "surface")
		end)
		UserInputService.InputBegan:Connect(function(input, processed)
			if not processed and input.KeyCode == Enum.KeyCode.F8 then
				PanelHost.toggle(gallery)
			end
		end)
	end
end

return UIController
