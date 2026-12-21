--!strict
-- Lounge-only screens: create a room, join one with a code.
-- The room browser (Milestone 4) is added here too.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Places = require(ReplicatedStorage.Shared.Config.Places)
local UIController = require(script.Parent.UIController)
local PanelHost = require(script.Parent.Parent.UI.Screens.PanelHost)
local CreateRoomPanel = require(script.Parent.Parent.UI.Screens.CreateRoomPanel)
local JoinCodePanel = require(script.Parent.Parent.UI.Screens.JoinCodePanel)
local LoungeScreen = require(script.Parent.Parent.UI.Screens.LoungeScreen)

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
	local browser = UIController.browser
	assert(browser, "UIController.start must run first")
	browser.CreateRequested:Connect(function()
		PanelHost.show(create)
	end)

	local createButton = rail:add("CreateRoom", "plus", "Create a room", 1)
	local joinButton = rail:add("JoinCode", "lock", "Join with a code", 2)
	createButton.Activated:Connect(function()
		PanelHost.toggle(create)
	end)
	joinButton.Activated:Connect(function()
		PanelHost.toggle(join)
	end)

	-- The Lounge room itself is the lobby: the LED wall shows the leaders and live rooms,
	-- so the browser no longer opens on arrival (Servers in the top bar opens it).
	task.spawn(function()
		local map = workspace:WaitForChild("Lounge", 30)
		local screen = map and map:WaitForChild("Screen", 30)
		local data = ReplicatedStorage:WaitForChild("HR_Lounge", 30)
		if screen and screen:IsA("BasePart") and data and data:IsA("Folder") then
			LoungeScreen.start(screen, data)
		else
			warn("[HR] Lounge screen not found: is assets/maps/Lounge.rbxm synced into Workspace?")
		end
	end)
	PanelHost.Changed:Connect(function(panel)
		createButton:setVariant(if panel == create then "active" else "surface")
		joinButton:setVariant(if panel == join then "active" else "surface")
	end)
end

return LoungeController
