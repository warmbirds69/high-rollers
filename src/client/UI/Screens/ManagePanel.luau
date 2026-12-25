--!nonstrict
-- Manage server: the host's and mods' button on the left rail, and its panel.
--   Map       : pick another map; it changes for everyone, after the game if one is running
--   Shortcuts : Play Game, and Players and seats (mute, seat, mod...)
--   Room      : host only. The room's name, whether it is private, and pictures in the chat
-- The server checks every request (MapSwitch, RoomStateService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Limits = require(ReplicatedStorage.Shared.Config.Limits)
local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local Toggle = require(script.Parent.Parent.Components.Toggle)
local TextField = require(script.Parent.Parent.Components.TextField)
local PicturePicker = require(script.Parent.Parent.Components.PicturePicker)
local MapTiles = require(script.Parent.Parent.Components.MapTiles)
local Toast = require(script.Parent.Parent.Components.Toast)
local PanelHost = require(script.Parent.PanelHost)
local RoomContext = require(script.Parent.Parent.Parent.Controllers.RoomContext)

export type Options = {
	folder: Instance, -- ReplicatedStorage.HR_Room
	openGames: () -> (),
	openPlayers: () -> (),
}

local ManagePanel = {}

local RAIL_ID = "ManageServer"
local RAIL_ORDER = 99 -- under the shop and emotes

local function ask(remote: string, request: any): boolean
	local ok, result = pcall(NetClient.invoke, remote, request)
	if ok and type(result) == "table" and result.ok then
		return true
	end
	local message = if ok
			and type(result) == "table"
			and type(result.message) == "string"
		then result.message
		else "That didn't work. Wait a moment and try again."
	Toast.show(message, "error", 4)
	return false
end

local function build(options: Options): Panel.Panel
	local folder = options.folder
	local function attr(name: string, default: any): any
		local value = folder:GetAttribute(name)
		return if value == nil then default else value
	end
	local function here(): string
		return attr("EnvironmentId", Environments.default)
	end

	local panel = Panel.new({
		title = "Manage server",
		art = "settings",
		subtitle = "Changes here are for everyone in the room.",
		width = 620,
		maxHeight = 640,
		keepOpen = true, -- a stray tap must not lose the name you're typing
	})

	-- Map
	Panel.section("Map", 1).Parent = panel.Body
	local tiles = MapTiles.new({ selected = here(), height = 96, layoutOrder = 2 })
	tiles.Instance.Parent = panel.Body
	local change = Button.new({
		text = "Change map",
		variant = "primary",
		width = UDim.new(1, 0),
		layoutOrder = 3,
	})
	change.Instance.Parent = panel.Body

	-- Shortcuts
	local games = Button.new({
		text = "Play Game",
		variant = "secondary",
		art = "cards",
		width = UDim.new(0.5, -Theme.Space.S / 2),
		layoutOrder = 1,
	})
	local players = Button.new({
		text = "Players and seats",
		variant = "secondary",
		art = "players",
		width = UDim.new(0.5, -Theme.Space.S / 2),
		layoutOrder = 2,
	})
	games.Activated:Connect(options.openGames)
	players.Activated:Connect(options.openPlayers)
	Create("Frame", {
		Name = "Shortcuts",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.Size.ControlHeight),
		LayoutOrder = 4,
		Children = {
			Style.list(Enum.FillDirection.Horizontal, Theme.Space.S),
			games.Instance,
			players.Instance,
		},
		Parent = panel.Body,
	})

	-- Room (host only)
	local roomSection = Panel.section("Room name", 5)
	roomSection.Parent = panel.Body
	local name = TextField.new({
		placeholder = "What's the room about?",
		maxLength = Limits.Room.TopicMaxLength,
	})
	name.Instance.Size = UDim2.new(1, -96 - Theme.Space.S, 0, Theme.Size.ControlHeight)
	local save = Button.new({ text = "Save", variant = "primary", width = UDim.new(0, 96), layoutOrder = 2 })
	local nameRow: Frame = Create("Frame", {
		Name = "NameRow",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.Size.ControlHeight),
		LayoutOrder = 6,
		Children = {
			Style.list(Enum.FillDirection.Horizontal, Theme.Space.S),
			name.Instance,
			save.Instance,
		},
		Parent = panel.Body,
	})
	local privateToggle = Toggle.new(attr("Private", false))
	local privateRow =
		Panel.field("Private room", "Only people with the room code can join.", privateToggle.Instance, 7)
	privateRow.Parent = panel.Body
	local picturesToggle = Toggle.new(true)
	local picturesRow = Panel.field(
		"Pictures in chat",
		"Players with the Pictures pass can post them.",
		picturesToggle.Instance,
		8
	)
	picturesRow.Parent = panel.Body

	local changing = false -- our own request is on its way
	local shownName = ""

	local function refreshMap()
		local id, waiting, moving = tiles:get(), attr("NextMap", ""), attr("MovingTo", "") ~= ""
		local playing = attr("Game", "") ~= ""
		tiles:setTag(if waiting ~= "" then waiting else here(), if waiting ~= "" then "Next" else "Here")
		local text, able = "Change map", true
		if moving then
			text, able = "Changing the map", false
		elseif id == here() then
			able = waiting ~= ""
			text = if able then "Stay here" else "You're here"
		elseif id == waiting then
			text, able = "Moving here after the game", false
		elseif playing then
			text = "Change after this game"
		end
		change:setText(text)
		change:setDisabled(changing or not able)
		games:setDisabled(playing or moving)
	end

	local function refreshName()
		local typed = name:getText()
		local length = utf8.len(typed) or 0
		save:setDisabled(typed == shownName or length < Limits.Room.NameMinLength)
	end

	local function refreshRoom()
		local host = RoomContext.hostUserId() == Players.LocalPlayer.UserId
		roomSection.Visible = host
		nameRow.Visible = host
		privateRow.Visible = host and attr("JoinCode", "") ~= ""
		privateToggle:set(attr("Private", false))
		picturesRow.Visible = host and PicturePicker.access() ~= "none"
		picturesToggle:set(not attr(PictureRules.OFF_ATTRIBUTE, false))
		-- Follow the real name, unless a new one is being typed.
		local current = attr("RoomName", "")
		if name:getText() == shownName then
			name:setText(current)
		end
		shownName = current
		refreshName()
	end

	tiles.Changed:Connect(refreshMap)
	change.Activated:Connect(function()
		if changing then
			return
		end
		changing = true
		change:setLoading(true)
		ask("Room_SetMap", tiles:get())
		changing = false
		change:setLoading(false)
		refreshMap()
	end)

	local saving = false
	local function saveName()
		local typed = name:getText()
		if saving or typed == shownName or (utf8.len(typed) or 0) < Limits.Room.NameMinLength then
			return
		end
		saving = true
		save:setLoading(true)
		if ask("Room_Edit", { name = typed }) then
			shownName = attr("RoomName", "")
			name:setText(shownName) -- as the server saved it
			Toast.show("Room name changed.", "success", 3)
		end
		saving = false
		save:setLoading(false)
		refreshName()
	end
	save.Activated:Connect(saveName)
	name.Submitted:Connect(saveName)
	name.Changed:Connect(refreshName)

	privateToggle.Changed:Connect(function(value)
		privateToggle:setDisabled(true)
		if ask("Room_Edit", { private = value }) then
			Toast.show(
				if value then "Only people with the code can join now." else "Anyone can find this room now.",
				"success",
				4
			)
		end
		privateToggle:setDisabled(false)
		privateToggle:set(attr("Private", false))
	end)

	picturesToggle.Changed:Connect(function(value)
		picturesToggle:setDisabled(true)
		if ask("Room_Edit", { pictures = value }) then
			Toast.show(
				if value then "Pictures can be posted in chat." else "Pictures are off in this room's chat.",
				"success",
				4
			)
		end
		picturesToggle:setDisabled(false)
		picturesToggle:set(not attr(PictureRules.OFF_ATTRIBUTE, false))
	end)
	PicturePicker.watchAccess(refreshRoom)

	for _, attribute in { "NextMap", "MovingTo", "Game" } do
		folder:GetAttributeChangedSignal(attribute):Connect(refreshMap)
	end
	folder:GetAttributeChangedSignal("EnvironmentId"):Connect(function()
		tiles:set(here())
		refreshMap()
	end)
	for _, attribute in { "RoomName", "Private", "HostUserId", "JoinCode", PictureRules.OFF_ATTRIBUTE } do
		folder:GetAttributeChangedSignal(attribute):Connect(refreshRoom)
	end
	refreshMap()
	refreshRoom()
	return panel
end

-- `rail` is the left rail (UIController.rail).
function ManagePanel.start(rail, options: Options)
	local player = Players.LocalPlayer
	local panel: Panel.Panel? = nil
	local shown = false

	local function refresh()
		local staff = RoomContext.isStaff(player)
		if staff == shown then
			return
		end
		shown = staff
		if staff then
			rail:add(RAIL_ID, "settings", "Manage", "Manage server", RAIL_ORDER).Activated:Connect(function()
				panel = panel or build(options)
				PanelHost.toggle(panel :: Panel.Panel)
			end)
		else
			rail:remove(RAIL_ID)
			if panel and PanelHost.current() == panel then
				PanelHost.hide()
			end
		end
	end
	options.folder:GetAttributeChangedSignal("HostUserId"):Connect(refresh)
	player:GetAttributeChangedSignal("HR_Mod"):Connect(refresh)
	refresh()
end

return ManagePanel
