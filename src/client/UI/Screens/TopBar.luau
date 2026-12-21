--!nonstrict
-- Top bar in Roblox's top row (as in the references), inside Layers.topBarArea():
--   left:  [Servers]  [chat]  [players: live count]     right: [settings]
-- No menu or mic icons of ours: Roblox's own menu and mic buttons sit right beside
-- this bar, so copies would read as duplicates. Voice status lives in Settings.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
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
	setPlayersOpen: (self: TopBar, open: boolean) -> (),
	setMenuOpen: (self: TopBar, open: boolean) -> (),
	setServersOpen: (self: TopBar, open: boolean) -> (),
	setChatOpen: (self: TopBar, open: boolean) -> (),
}

local PILL_HEIGHT = 44

local function pill(name: string, children: { Instance }, props: { [string]: any }?): Frame
	local frame = Create("Frame", {
		Name = name,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Size = UDim2.fromOffset(0, PILL_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.stroke(Theme.Color.Line),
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

local function roundIcon(icon: string, name: string, tooltip: string)
	local button = IconButton.new({ icon = icon, accessibleName = name, variant = "ghost" })
	button.Instance.Size = UDim2.fromOffset(PILL_HEIGHT - 4, PILL_HEIGHT - 4)
	local glyph = button.Instance:FindFirstChildOfClass("ImageLabel")
	if glyph then
		glyph.Size = UDim2.fromOffset(22, 22) -- same visual weight as Roblox's top bar icons
	end
	local corner = button.Instance:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = UDim.new(1, 0)
	end
	Tooltip.attach(button.Instance, tooltip)
	return button
end

-- A text pill button: [icon  Label], highlighted while its screen is open.
local function textButton(icon: string, label: string)
	local activated = Signal.new() :: Signal.Signal<>
	local scale = Create("UIScale", {})
	local glyph = Style.icon(icon, 20, Theme.Color.Text, { LayoutOrder = 1 })
	local text = Style.text("BodyStrong", label, { LayoutOrder = 2 })
	local button: TextButton = Create("TextButton", {
		Name = label,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Color.CardHover,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, PILL_HEIGHT - 4),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.padding(0, 14, 0, 12),
			Style.list(
				Enum.FillDirection.Horizontal,
				8,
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
	local servers, serversActivated, setServersOpen = textButton("server", "Servers")
	Tooltip.attach(servers, "Browse games and rooms")

	local chat = roundIcon("message-circle", "Chat", "Show or hide chat")

	local countLabel = Style.text("BodyStrong", "0", { Name = "Count", LayoutOrder = 2 })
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
			Style.spacer(10, 1, 0),
			Style.icon("users", 20, Theme.Color.Text, { LayoutOrder = 1 }),
			countLabel,
			Style.spacer(12, 1, 3),
			Style.corner(Theme.Radius.Pill),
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
	Players.PlayerAdded:Connect(updateCount)
	Players.PlayerRemoving:Connect(function()
		-- PlayerRemoving fires before the player leaves the list.
		task.defer(updateCount)
	end)
	updateCount()

	local settings = roundIcon("settings", "Settings", "Settings")

	local left: Frame = Create("Frame", {
		Name = "Left",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -PILL_HEIGHT - 8, 0, PILL_HEIGHT),
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			pill("ServersPill", { servers }, { LayoutOrder = 1 }),
			pill("ChatPill", { chat.Instance }, { LayoutOrder = 2 }),
			pill("PlayersPill", { players }, { LayoutOrder = 3 }),
		},
	})
	local right = pill("SettingsPill", { settings.Instance }, {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.fromScale(1, 0.5),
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
	} :: TopBar

	function self:setMenuOpen(open: boolean)
		settings:setVariant(if open then "active" else "ghost")
	end

	function self:setServersOpen(open: boolean)
		setServersOpen(open)
	end

	function self:setPlayersOpen(open: boolean)
		players.BackgroundTransparency = if open then 0 else 1
	end

	function self:setChatOpen(open: boolean)
		chat:setVariant(if open then "active" else "ghost")
	end

	return self
end

return TopBar
