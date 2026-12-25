--!nonstrict
-- Top bar in Roblox's top row (as in the references), inside Layers.topBarArea():
--   left:  [Servers]  [chat]  [players: live count]     right: [settings]
-- No menu or mic icons of ours: Roblox's own menu and mic buttons sit right beside
-- this bar, so copies would read as duplicates. Voice status lives in Settings.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local EconomyRules = require(ReplicatedStorage.Shared.Economy.EconomyRules)
local RaisedHands = require(ReplicatedStorage.Shared.Room.RaisedHands)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)
local IconButton = require(script.Parent.Parent.Components.IconButton)
local Tooltip = require(script.Parent.Parent.Components.Tooltip)

local TopBar = {}

export type TopBar = {
	Instance: Frame,
	MenuActivated: Signal.Signal<>, -- settings
	ServersActivated: Signal.Signal<>,
	ChatActivated: Signal.Signal<>,
	PlayersActivated: Signal.Signal<>,
	ClubActivated: Signal.Signal<>, -- Credits, level and the Daily Vault
	setClubOpen: (self: TopBar, open: boolean) -> (),
	setPlayersOpen: (self: TopBar, open: boolean) -> (),
	setMenuOpen: (self: TopBar, open: boolean) -> (),
	setServersOpen: (self: TopBar, open: boolean) -> (),
	setRoomButtonsShown: (self: TopBar, shown: boolean) -> (), -- servers, chat and players
	setChatOpen: (self: TopBar, open: boolean) -> (),
	setChatUnread: (self: TopBar, count: number) -> (),
}

local PILL_HEIGHT = 44

local function pill(name: string, children: { Instance }, props: { [string]: any }?): Frame
	local frame = Create("Frame", {
		Name = name,
		BackgroundColor3 = Theme.Color.ButtonDark,
		Size = UDim2.fromOffset(0, PILL_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(),
			Chunky.rim(Theme.Color.Gold),
			Chunky.bevel(),
			Style.padding(0, 2),
			Style.list(
				Enum.FillDirection.Horizontal,
				2,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			table.unpack(children),
		},
	})
	if props then
		for key, value in props do
			frame[key] = value
		end
	end
	return frame
end

local function tileIcon(icon: string, art: string, name: string, tooltip: string)
	local button = IconButton.new({ icon = icon, art = art, accessibleName = name, variant = "ghost" })
	button.Instance.Size = UDim2.fromOffset(PILL_HEIGHT - 4, PILL_HEIGHT - 4)
	local glyph = button.Instance:FindFirstChildOfClass("ImageLabel")
	if glyph then
		glyph.Size = UDim2.fromOffset(32, 32)
	end
	Tooltip.attach(button.Instance, tooltip)
	return button
end

-- A text pill button: [icon  Label], highlighted while its screen is open.
local function textButton(art: string, label: string)
	local activated = Signal.new() :: Signal.Signal<>
	local scale = Create("UIScale", {})
	local glyph = Style.art(art, 30, { LayoutOrder = 1 })
	local text = Style.text("Button", label, { LayoutOrder = 2 })
	Chunky.ink(text)
	local button: TextButton = Create("TextButton", {
		Name = label,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Color.CardHover,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, PILL_HEIGHT - 4),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.corner(Theme.Radius.Control),
			Style.padding(0, 12, 0, 8),
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			scale,
			glyph,
			text,
		},
	})
	local open, hovering = false, false
	local function refresh()
		local fill = if open then Theme.Color.Purple else Theme.Color.CardHover
		local alpha = if open or hovering then 0 else 1
		Motion.play(button, "Hover", { BackgroundColor3 = fill, BackgroundTransparency = alpha })
	end
	Interact.attach(button, {
		hover = function(v)
			hovering = v
			refresh()
		end,
		press = function(v)
			Motion.play(scale, "Press", { Scale = if v then Theme.PressScale else 1 })
		end,
	})
	button.Activated:Connect(function()
		activated:Fire()
	end)
	return button, activated, function(v: boolean)
		open = v
		refresh()
	end
end

function TopBar.new(): TopBar
	local servers, serversActivated, setServersOpen = textButton("servers", "Servers")
	Tooltip.attach(servers, "Browse games and rooms")

	local chat = tileIcon("message-circle", "chat", "Chat", "Show or hide chat")

	local countLabel = Style.text("Button", "0", { Name = "Count", LayoutOrder = 2 })
	Chunky.ink(countLabel)
	-- How many people in the audience have a hand up.
	local handsLabel = Style.text("Label", "", {
		TextColor3 = Color3.new(1, 1, 1),
		TextSize = 12,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local handsBadge: Frame = Create("Frame", {
		Name = "HandsUp",
		BackgroundColor3 = Theme.Color.Danger,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(20, 20),
		Visible = false,
		Children = { Style.corner(Theme.Radius.Pill), Chunky.outline(2), handsLabel },
	})
	-- The button's right end, so the badge sits on its top right corner.
	local playersEnd: Frame = Create("Frame", {
		Name = "End",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 6, 1, 0),
		LayoutOrder = 3,
		Children = { handsBadge },
	})
	local players: TextButton = Create("TextButton", {
		Name = "Players",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Color.Purple,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, PILL_HEIGHT - 4),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.spacer(2, 1, 0),
			Style.art("players", 30, { LayoutOrder = 1 }),
			countLabel,
			playersEnd,
			Style.corner(Theme.Radius.Control),
		},
	})
	Tooltip.attach(players, "Players and seats")
	local playersActivated = Signal.new() :: Signal.Signal<>
	players.Activated:Connect(function()
		playersActivated:Fire()
	end)
	local function updateCount()
		countLabel.Text = tostring(#Players:GetPlayers())
	end
	local function updateHands()
		local up = 0
		for _, player in Players:GetPlayers() do
			if player:GetAttribute(RaisedHands.ATTRIBUTE) ~= nil then
				up += 1
			end
		end
		handsBadge.Visible = up > 0
		handsLabel.Text = tostring(up)
	end
	local function watchHand(player: Player)
		player:GetAttributeChangedSignal(RaisedHands.ATTRIBUTE):Connect(updateHands)
	end
	Players.PlayerAdded:Connect(function(player)
		watchHand(player)
		updateCount()
	end)
	Players.PlayerRemoving:Connect(function()
		-- PlayerRemoving fires before the player leaves the list.
		task.defer(updateCount)
		task.defer(updateHands)
	end)
	for _, player in Players:GetPlayers() do
		watchHand(player)
	end
	updateCount()
	updateHands()

	local settings = tileIcon("settings", "settings", "Settings", "Settings")

	-- Club pill: [Lv n]  [◆ Credits]  (gold dot while today's Daily Vault is unopened).
	local me = Players.LocalPlayer
	local levelText = Style.text("Button", "Lv 1", { LayoutOrder = 2, TextColor3 = Theme.Color.PurpleSoft })
	local creditText = Style.text("Button", "0", { LayoutOrder = 4, TextColor3 = Theme.Color.GoldSoft })
	Chunky.ink(levelText)
	Chunky.ink(creditText)
	local readyDot: Frame = Create("Frame", {
		Name = "VaultReady",
		BackgroundColor3 = Theme.Color.Gold,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0, 6),
		Size = UDim2.fromOffset(10, 10),
		Visible = false,
		ZIndex = 3,
		Children = { Style.corner(Theme.Radius.Pill), Style.stroke(Theme.Color.Base, 2, 0) },
	})
	local club: TextButton = Create("TextButton", {
		Name = "Club",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Color.Purple,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, PILL_HEIGHT - 4),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.corner(Theme.Radius.Control),
			Style.padding(0, 12, 0, 6),
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.art("crown", 30, { LayoutOrder = 1 }),
			levelText,
			Style.art("credits", 28, { LayoutOrder = 3 }),
			creditText,
			readyDot,
		},
	})
	Tooltip.attach(club, "Credits, level and your Daily Vault")
	local clubActivated = Signal.new() :: Signal.Signal<>
	club.Activated:Connect(function()
		clubActivated:Fire()
	end)
	local function showClub()
		local credits = me:GetAttribute("HR_Credits")
		local xp = me:GetAttribute("HR_XP")
		local lastDay = me:GetAttribute("HR_VaultDay")
		creditText.Text = EconomyRules.format(if type(credits) == "number" then credits else 0)
		levelText.Text = `Lv {EconomyRules.levelOf(if type(xp) == "number" then xp else 0)}`
		readyDot.Visible = type(lastDay) == "number"
			and EconomyRules.dayOf(workspace:GetServerTimeNow()) > lastDay
	end
	for _, attribute in { "HR_Credits", "HR_XP", "HR_VaultDay" } do
		me:GetAttributeChangedSignal(attribute):Connect(showClub)
	end
	task.spawn(function()
		-- The vault opens at the UTC day change, so look again every minute.
		while true do
			showClub()
			task.wait(60)
		end
	end)

	local serversPill = pill("ServersPill", { servers }, { LayoutOrder = 1 })
	local chatPill = pill("ChatPill", { chat.Instance }, { LayoutOrder = 2 })
	local playersPill = pill("PlayersPill", { players }, { LayoutOrder = 3 })
	local left: Frame = Create("Frame", {
		Name = "Left",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.new(0.5, 0, 0, PILL_HEIGHT),
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			serversPill,
			chatPill,
			playersPill,
		},
	})
	local right: Frame = Create("Frame", {
		Name = "Right",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
		Size = UDim2.fromOffset(0, PILL_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Right,
				Enum.VerticalAlignment.Center
			),
			pill("ClubPill", { club }, { LayoutOrder = 1 }),
			pill("SettingsPill", { settings.Instance }, { LayoutOrder = 2 }),
		},
	})

	local root: Frame = Create("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.new(1, -16, 0, PILL_HEIGHT),
		Children = { left, right },
		Parent = Layers.topBarArea(),
	})
	Layers.applyScale(left, 1)
	Layers.applyScale(right, 1)

	-- The room bar goes between these two groups when it fits there (RoomHeader).
	local function measure()
		local from = root.AbsolutePosition.X
		for _, each in { serversPill, chatPill, playersPill } do
			if each.Visible then
				from = math.max(from, each.AbsolutePosition.X + each.AbsoluteSize.X)
			end
		end
		ScreenState.TopRowFree:set(Vector2.new(from, right.AbsolutePosition.X))
	end
	for _, each in { serversPill, chatPill, playersPill, right, root } do
		each:GetPropertyChangedSignal("AbsolutePosition"):Connect(measure)
		each:GetPropertyChangedSignal("AbsoluteSize"):Connect(measure)
	end
	measure()

	local menuActivated = Signal.new() :: Signal.Signal<>
	local chatActivated = Signal.new() :: Signal.Signal<>
	settings.Activated:Connect(function()
		menuActivated:Fire()
	end)
	chat.Activated:Connect(function()
		chatActivated:Fire()
	end)

	local self = {
		Instance = root,
		MenuActivated = menuActivated,
		ServersActivated = serversActivated,
		ChatActivated = chatActivated,
		PlayersActivated = playersActivated,
		ClubActivated = clubActivated,
	} :: TopBar

	function self:setClubOpen(open: boolean)
		club.BackgroundTransparency = if open then 0 else 1
	end

	function self:setMenuOpen(open: boolean)
		settings:setVariant(if open then "active" else "ghost")
	end

	function self:setServersOpen(open: boolean)
		setServersOpen(open)
	end

	function self:setRoomButtonsShown(shown: boolean)
		for _, each in { serversPill, chatPill, playersPill } do
			each.Visible = shown
		end
	end

	function self:setPlayersOpen(open: boolean)
		players.BackgroundTransparency = if open then 0 else 1
	end

	function self:setChatOpen(open: boolean)
		chat:setVariant(if open then "active" else "ghost")
	end

	function self:setChatUnread(count: number)
		chat:setBadge(count)
	end

	return self
end

return TopBar
