--!strict
-- Lounge-only screens: create a room, join one with a code.
-- The room browser (Milestone 4) is added here too.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Places = require(ReplicatedStorage.Shared.Config.Places)
local UIController = require(script.Parent.UIController)
local PanelHost = require(script.Parent.Parent.UI.Screens.PanelHost)
local CreateRoomPanel = require(script.Parent.Parent.UI.Screens.CreateRoomPanel)
local JoinCodePanel = require(script.Parent.Parent.UI.Screens.JoinCodePanel)
local BrowserPanels = require(script.Parent.Parent.UI.Screens.BrowserPanels)

local LoungeController = {}

function LoungeController.start()
	if Places.kindOf(game.PlaceId) == "Room" then
		return
	end
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	if ReplicatedStorage:FindFirstChild("HR_Room") then
		return -- an unpublished Room place file
	end
	local rail = UIController.rail
	assert(rail, "UIController.start must run first")

	local create = CreateRoomPanel.new()
	local join = JoinCodePanel.new()
	local browser = BrowserPanels.new(PanelHost)
	browser.CreateRequested:Connect(function()
		PanelHost.show(create)
	end)

	local browseButton = rail:add("Browse", "server", "Browse games and rooms", 0)
	browseButton.Activated:Connect(function()
		local open = PanelHost.current()
		if open == browser.games or open == browser.rooms then
			PanelHost.hide()
		else
			browser.openGames()
		end
	end)
	local createButton = rail:add("CreateRoom", "plus", "Create a room", 1)
	local joinButton = rail:add("JoinCode", "lock", "Join with a code", 2)
	createButton.Activated:Connect(function()
		PanelHost.toggle(create)
	end)
	joinButton.Activated:Connect(function()
		PanelHost.toggle(join)
	end)
	PanelHost.Changed:Connect(function(panel)
		local browsing = panel ~= nil and (panel == browser.games or panel == browser.rooms)
		browseButton:setVariant(if browsing then "active" else "surface")
		createButton:setVariant(if panel == create then "active" else "surface")
		joinButton:setVariant(if panel == join then "active" else "surface")
	end)
end

return LoungeController
