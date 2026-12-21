--!nonstrict
-- Top bar in Roblox's top row, right of the Roblox buttons (as in the references).
-- Placed inside Layers.topBarArea(), which follows GuiService.TopbarInset.
-- Only controls that work today are shown, in one pill:
--   [settings | players: live count]
-- No menu or mic icons here: Roblox's own menu and mic buttons sit right beside
-- this bar, so copies would read as duplicates. Voice status lives in Settings.
-- Servers (Milestone 4) and chat (Milestone 6) are added by those milestones.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local IconButton = require(script.Parent.Parent.Components.IconButton)
local Tooltip = require(script.Parent.Parent.Components.Tooltip)

local TopBar = {}

export type TopBar = {
	Instance: Frame,
	MenuActivated: Signal.Signal<>,
	setMenuOpen: (self: TopBar, open: boolean) -> (),
	-- In a room: shows the room's name and join code in a second pill.
	setRoomInfo: (self: TopBar, name: string, code: string, private: boolean) -> (),
}

local PILL_HEIGHT = 44

local function pill(name: string, order: number, children: { Instance }): Frame
	return Create("Frame", {
		Name = name,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Size = UDim2.fromOffset(0, PILL_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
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
end

function TopBar.new(): TopBar
	local menuActivated = Signal.new() :: Signal.Signal<>

	local menu = IconButton.new({
		icon = "settings",
		accessibleName = "Settings",
		variant = "ghost",
		layoutOrder = 1,
	})
	menu.Instance.Size = UDim2.fromOffset(PILL_HEIGHT - 4, PILL_HEIGHT - 4)
	-- Match the visual weight of Roblox's own top bar icons (about 22px).
	local menuIcon = menu.Instance:FindFirstChildOfClass("ImageLabel")
	if menuIcon then
		menuIcon.Size = UDim2.fromOffset(22, 22)
	end
	local menuCorner = menu.Instance:FindFirstChildOfClass("UICorner")
	if menuCorner then
		menuCorner.CornerRadius = UDim.new(1, 0)
	end
	Tooltip.attach(menu.Instance, "Settings")
	menu.Activated:Connect(function()
		menuActivated:Fire()
	end)

	local divider: Frame = Create("Frame", {
		Name = "Divider",
		BackgroundColor3 = Theme.Color.Line,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(1, 20),
		LayoutOrder = 2,
	})

	local countLabel = Style.text("BodyStrong", "0", { Name = "Count", LayoutOrder = 2 })
	local players: Frame = Create("Frame", {
		Name = "Players",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, PILL_HEIGHT - 4),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 3,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.spacer(6, 1, 0),
			Style.icon("users", 20, Theme.Color.Text, { LayoutOrder = 1 }),
			countLabel,
			Style.spacer(10, 1, 3),
		},
	})
	Tooltip.attach(players, "Players in this server")
	local function updateCount()
		countLabel.Text = tostring(#Players:GetPlayers())
	end
	Players.PlayerAdded:Connect(updateCount)
	Players.PlayerRemoving:Connect(function()
		-- PlayerRemoving fires before the player leaves the list.
		task.defer(updateCount)
	end)
	updateCount()

	local root: Frame = Create("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.new(1, -16, 0, PILL_HEIGHT),
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			pill("Main", 1, { menu.Instance, divider, players }),
		},
		Parent = Layers.topBarArea(),
	})
	Layers.applyScale(root, 1)

	local self = { Instance = root, MenuActivated = menuActivated } :: TopBar

	function self:setMenuOpen(open: boolean)
		menu:setVariant(if open then "active" else "ghost")
	end

	local roomPill: Frame? = nil
	function self:setRoomInfo(name: string, code: string, private: boolean)
		if roomPill then
			roomPill:Destroy()
			roomPill = nil
		end
		if name == "" and code == "" then
			return
		end
		local children: { Instance } = {
			Style.spacer(6, 1, 0),
			Style.icon(
				if private then "lock" else "door-open",
				18,
				Theme.Color.TextMuted,
				{ LayoutOrder = 1 }
			),
			Style.text("BodyStrong", name, {
				Name = "RoomName",
				LayoutOrder = 2,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}),
		}
		if code ~= "" then
			table.insert(
				children,
				Create("Frame", {
					Name = "Divider",
					BackgroundColor3 = Theme.Color.Line,
					BorderSizePixel = 0,
					Size = UDim2.fromOffset(1, 20),
					LayoutOrder = 3,
				})
			)
			table.insert(children, Style.text("Meta", "Code", { LayoutOrder = 4 }))
			table.insert(
				children,
				Style.text(
					"BodyStrong",
					code,
					{ Name = "Code", LayoutOrder = 5, TextColor3 = Theme.Color.Gold }
				)
			)
		end
		table.insert(children, Style.spacer(10, 1, 6))
		local frame = pill("Room", 2, children)
		local list = frame:FindFirstChildOfClass("UIListLayout")
		if list then
			list.Padding = UDim.new(0, 8)
		end
		if code ~= "" then
			Tooltip.attach(frame, "Share the code so friends can join from the Lounge")
		end
		frame.Parent = root
		roomPill = frame
	end

	return self
end

return TopBar
