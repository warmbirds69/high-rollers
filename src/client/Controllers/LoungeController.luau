--!strict
-- The Lounge place: a menu screen over the Gold Room (UI/Screens/MenuScreen and
-- MenuBackdrop). Create a room, join one, or enter a code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Places = require(ReplicatedStorage.Shared.Config.Places)
local UIController = require(script.Parent.UIController)
local MenuBackdrop = require(script.Parent.MenuBackdrop)
local PanelHost = require(script.Parent.Parent.UI.Screens.PanelHost)
local CreateRoomPanel = require(script.Parent.Parent.UI.Screens.CreateRoomPanel)
local JoinCodePanel = require(script.Parent.Parent.UI.Screens.JoinCodePanel)
local MenuScreen = require(script.Parent.Parent.UI.Screens.MenuScreen)

local LoungeController = {}

function LoungeController.start()
	if Places.kindOf(game.PlaceId) == "Room" then
		return
	end
	if not game:IsLoaded() then
		game.Loaded:Wait()
	end
	if Places.kindOf(game.PlaceId) ~= "Lounge" and ReplicatedStorage:FindFirstChild("HR_Room") then
		return -- an unpublished Room place file
	end
	local browser = UIController.browser
	assert(browser, "UIController.start must run first")

	local create = CreateRoomPanel.new()
	local join = JoinCodePanel.new()
	browser.CreateRequested:Connect(function()
		PanelHost.show(create)
	end)

	task.spawn(MenuBackdrop.start) -- decoration only: never holds up the menu

	local data = ReplicatedStorage:WaitForChild("HR_Lounge", 30)
	if not (data and data:IsA("Folder")) then
		warn("[HR] Menu: no data from the server (ReplicatedStorage.HR_Lounge).")
		data = Instance.new("Folder") -- the buttons still work without it
	end
	MenuScreen.start(data :: Folder, {
		create = function()
			PanelHost.show(create)
		end,
		browse = browser.browse,
		code = function()
			PanelHost.show(join)
		end,
	})
end

return LoungeController
