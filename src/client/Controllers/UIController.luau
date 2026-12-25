--!strict
-- Builds the HIGH ROLLERS interface and wires screens together.
-- Each later milestone registers its own screens here (browser, chat, seat bar...).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Viewport = require(script.Parent.Parent.UI.Core.Viewport)
local Layers = require(script.Parent.Parent.UI.Core.Layers)
local ScreenState = require(script.Parent.Parent.UI.Core.ScreenState)
local Icons = require(script.Parent.Parent.UI.Core.Icons)
local Toast = require(script.Parent.Parent.UI.Components.Toast)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local PanelHost = require(script.Parent.Parent.UI.Screens.PanelHost)
local TopBar = require(script.Parent.Parent.UI.Screens.TopBar)
local LeftRail = require(script.Parent.Parent.UI.Screens.LeftRail)
local SettingsPanel = require(script.Parent.Parent.UI.Screens.SettingsPanel)
local ChatPanel = require(script.Parent.Parent.UI.Screens.ChatPanel)
local BrowserPanels = require(script.Parent.Parent.UI.Screens.BrowserPanels)
local CreateRoomPanel = require(script.Parent.Parent.UI.Screens.CreateRoomPanel)
local Panel = require(script.Parent.Parent.UI.Components.Panel)
local PlayersPanel = require(script.Parent.Parent.UI.Screens.PlayersPanel)
local ClubPanel = require(script.Parent.Parent.UI.Screens.ClubPanel)

local UIController = {}

-- Set by start(); other controllers add their screens to these.
UIController.topBar = nil :: TopBar.TopBar?
UIController.rail = nil :: LeftRail.LeftRail?
UIController.browser = nil :: BrowserPanels.Browser?
UIController.createRoom = nil :: Panel.Panel?
UIController.playersPanel = nil :: Panel.Panel?

-- Roblox's own chat window and player list sit where our chat column and settings go.
-- Our chat uses TextChatService underneath, so filtering and bubble chat are unchanged.
local function hideRobloxDuplicates()
	TextChatService.ChatWindowConfiguration.Enabled = false
	TextChatService.ChatInputBarConfiguration.Enabled = false
	-- No chat bubbles over avatars: messages live in the chat column only.
	TextChatService.BubbleChatConfiguration.Enabled = false
	for _, kind in { Enum.CoreGuiType.Chat, Enum.CoreGuiType.PlayerList } do
		-- SetCoreGuiEnabled can fail if called before the core scripts load; retry briefly.
		for _ = 1, 10 do
			if pcall(StarterGui.SetCoreGuiEnabled, StarterGui, kind, false) then
				break
			end
			task.wait(0.5)
		end
	end
end

-- Tells the player when their progress isn't being saved in this server.
local DATA_NOTICES: { [string]: { text: string, kind: Toast.Kind } } = {
	Offline = {
		text = if RunService:IsStudio()
			then "Saving is off in Studio. Turn on Studio access to API services to test saving."
			else "Your progress can't be saved in this server right now.",
		kind = "info",
	},
	Lost = { text = "You joined from another server, so this one stopped saving.", kind = "error" },
}

local function watchDataStatus()
	local player = Players.LocalPlayer
	local shown: { [string]: boolean } = {}
	local function check()
		local status = player:GetAttribute("HR_DataStatus")
		if type(status) ~= "string" then
			return
		end
		local notice = DATA_NOTICES[status]
		if notice and not shown[status] then
			shown[status] = true
			Toast.show(notice.text, notice.kind, 6)
		end
	end
	player:GetAttributeChangedSignal("HR_DataStatus"):Connect(check)
	check()
end

function UIController.start()
	Viewport.start()
	Layers.get()

	local topBar = TopBar.new()
	local rail = LeftRail.new()
	local settings = SettingsPanel.new()
	UIController.topBar = topBar
	UIController.rail = rail
	task.spawn(hideRobloxDuplicates)
	watchDataStatus()
	NetClient.on("Moderation_Notice", function(text: string, kind: Toast.Kind)
		if type(text) == "string" then
			Toast.show(text, kind, 5)
		end
	end)

	-- Chat column (right). Always open when you join, on phones too (ayds); the chat button
	-- hides it and counts what you missed.
	-- The menu screen (the Lounge) has no chat, players or servers buttons, so it stays closed there.
	-- A phone has no room for it beside a table game's controls, so there it steps aside when
	-- the game waits for your move, and comes back after the game.
	local chat = ChatPanel.new()
	local inLounge = Places.kindOf(game.PlaceId) == "Lounge"
	chat:setVisible(not inLounge)
	topBar:setChatOpen(chat:isVisible())
	local unread = 0
	chat.VisibilityChanged:Connect(function(visible)
		topBar:setChatOpen(visible)
		unread = 0
		topBar:setChatUnread(0)
	end)
	chat.Received:Connect(function()
		if not chat:isVisible() then
			unread += 1
			topBar:setChatUnread(unread)
		end
	end)
	local steppedAside = false -- closed by the game, not the player: opens again after it
	ScreenState.MyTurn.Changed:Connect(function(myTurn)
		if myTurn and Viewport.isPhone() and not chat:isTyping() and chat:isVisible() then
			chat:setVisible(false)
			steppedAside = true
		end
	end)
	Players.LocalPlayer:GetAttributeChangedSignal("HR_InMatch"):Connect(function()
		if steppedAside and Players.LocalPlayer:GetAttribute("HR_InMatch") ~= true then
			steppedAside = false
			chat:setVisible(true)
		end
	end)
	topBar.ChatActivated:Connect(function()
		steppedAside = false
		chat:setVisible(not chat:isVisible())
	end)

	-- Servers browser, in every place.
	topBar:setRoomButtonsShown(not inLounge)
	local browser = BrowserPanels.new(PanelHost)
	UIController.browser = browser
	local createRoom = CreateRoomPanel.new()
	browser.CreateRequested:Connect(function()
		PanelHost.show(createRoom)
	end)
	UIController.createRoom = createRoom
	topBar.ServersActivated:Connect(function()
		local open = PanelHost.current()
		if open == browser.games or open == browser.rooms then
			PanelHost.hide()
		else
			browser.openGames()
		end
	end)
	PanelHost.Changed:Connect(function(panel)
		topBar:setServersOpen(panel ~= nil and (panel == browser.games or panel == browser.rooms))
	end)

	-- Players panel (players count in the top bar): seated, audience, seat picker.
	local playersPanel = PlayersPanel.new()
	UIController.playersPanel = playersPanel
	topBar.PlayersActivated:Connect(function()
		PanelHost.toggle(playersPanel)
	end)
	PanelHost.Changed:Connect(function(panel)
		topBar:setPlayersOpen(panel == playersPanel)
	end)

	NetClient.on("Teleport_Failed", function(message: string)
		Toast.show(message, "error", 6)
	end)

	-- Club pill: Credits, level and the Daily Vault (M10).
	topBar.ClubActivated:Connect(function()
		PanelHost.toggle(ClubPanel.get())
	end)
	PanelHost.Changed:Connect(function(panel)
		topBar:setClubOpen(panel ~= nil and panel == ClubPanel.get())
	end)
	NetClient.on("Economy_Notice", function(text: string)
		if type(text) == "string" then
			Toast.show(text, "success", 6)
		end
	end)

	topBar.MenuActivated:Connect(function()
		PanelHost.toggle(settings)
	end)
	PanelHost.Changed:Connect(function(panel)
		topBar:setMenuOpen(panel == settings)
	end)

	if RunService:IsStudio() then
		-- The gallery is a development tool (F8, no button); it is never built in live servers.
		local Gallery = require(script.Parent.Parent.UI.Gallery.Gallery)
		local gallery = Gallery.new()
		if not Icons.isAtlasUploaded() then
			-- Studio-only reminder: without the uploaded atlas every icon is invisible.
			Toast.show("Icons need the atlas upload: docs/TESTING-M1.md step 0.1", "error", 10)
		end
		UserInputService.InputBegan:Connect(function(input, processed)
			if not processed and input.KeyCode == Enum.KeyCode.F8 then
				PanelHost.toggle(gallery)
			end
		end)
	end
end

return UIController
