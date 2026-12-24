--!nonstrict
-- Lounge browser, game first and room second:
--   Games panel  one card per activity with its live room and player counts
--   Rooms panel  the chosen game's public rooms, busiest first, with search and Join
-- Both refresh on their own every REFRESH_SECONDS while open. Data comes from the
-- server (Room_Games / Room_List); joining is a server request (Room_Join).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Activities = require(ReplicatedStorage.Shared.Config.Activities)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Chip = require(script.Parent.Parent.Components.Chip)
local SearchField = require(script.Parent.Parent.Components.SearchField)
local Skeleton = require(script.Parent.Parent.Components.Skeleton)
local Toast = require(script.Parent.Parent.Components.Toast)

local BrowserPanels = {}

local REFRESH_SECONDS = 10

local function plural(n: number, one: string, many: string): string
	return `{n} {if n == 1 then one else many}`
end

-- A message with an optional action, used for empty, error and no-match states.
local function notice(icon: string, title: string, body: string, layoutOrder: number): (Frame, Frame)
	local actions: Frame = Create("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 4,
		Children = {
			Style.list(Enum.FillDirection.Horizontal, Theme.Space.S, Enum.HorizontalAlignment.Center),
		},
	})
	local frame: Frame = Create("Frame", {
		Name = "Notice",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = layoutOrder,
		Children = {
			Style.corner(Theme.Radius.Card),
			Style.padding(Theme.Space.XL, Theme.Space.L, Theme.Space.XL, Theme.Space.L),
			Style.list(Enum.FillDirection.Vertical, Theme.Space.S, Enum.HorizontalAlignment.Center),
			Style.icon(icon, 28, Theme.Color.TextMuted, { LayoutOrder = 1 }),
			Style.text("BodyStrong", title, {
				Name = "Title",
				LayoutOrder = 2,
				TextXAlignment = Enum.TextXAlignment.Center,
			}),
			Style.text("Meta", body, {
				Name = "Body",
				LayoutOrder = 3,
				Size = UDim2.fromScale(1, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Center,
			}),
			actions,
		},
	})
	return frame, actions
end

local function clear(container: Instance, keep: { [Instance]: boolean })
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") and not keep[child] then
			child:Destroy()
		end
	end
end

---------------------------------------------------------------- game card
local function gameCard(activity, layoutOrder: number)
	local activated = Signal.new()
	local stats = Style.text("Meta", "", {
		Name = "Stats",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -40, 0.5, 0),
		Size = UDim2.fromOffset(160, 20),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local scale = Create("UIScale", {})
	local card: TextButton = Create("TextButton", {
		Name = `Game_{activity.id}`,
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, 84),
		LayoutOrder = layoutOrder,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(2),
			Chunky.rim(),
			scale,
			Create("Frame", {
				Name = "Tile",
				BackgroundColor3 = Theme.Color.PurpleDeep,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 16, 0.5, 0),
				Size = UDim2.fromOffset(52, 52),
				Children = {
					Style.corner(Theme.Radius.Control),
					Style.art(activity.art, 40, {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					}),
				},
			}),
			Create("Frame", {
				Name = "Text",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(84, 0),
				Size = UDim2.new(1, -300, 1, 0),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						2,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					Style.text("CardTopic", activity.displayName, { LayoutOrder = 1 }),
					Style.text("Meta", activity.description, {
						LayoutOrder = 2,
						TextTruncate = Enum.TextTruncate.AtEnd,
						Size = UDim2.new(1, 0, 0, 18),
						AutomaticSize = Enum.AutomaticSize.None,
					}),
				},
			}),
			stats,
			Style.icon("chevron-right", 20, Theme.Color.TextMuted, {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -14, 0.5, 0),
			}),
		},
	})
	Interact.attach(card, {
		hover = function(v)
			Motion.play(
				card,
				"Hover",
				{ BackgroundColor3 = if v then Theme.Color.CardHover else Theme.Color.Card }
			)
		end,
		press = function(v)
			Motion.play(scale, "Press", { Scale = if v then Theme.PressScale else 1 })
		end,
	})
	card.Activated:Connect(function()
		activated:Fire()
	end)
	return {
		Instance = card,
		Activated = activated,
		setStats = function(rooms: number, players: number)
			stats.Text = `{plural(rooms, "room", "rooms")} · {players} playing`
		end,
	}
end

---------------------------------------------------------------- room card
local function roomCard(entry, layoutOrder: number, isHere: boolean, onJoin: (entry: any, button: any) -> ())
	local env = Environments.byId[entry.environmentId]
	local full = entry.players >= entry.maxPlayers
	local join = Button.new({
		text = if isHere then "You're here" elseif full then "Full" else "Join",
		variant = if full or isHere then "secondary" else "primary",
		art = if full or isHere then nil else "leave",
		layoutOrder = 3,
	})
	join:setDisabled(full or isHere)
	join.Activated:Connect(function()
		onJoin(entry, join)
	end)

	local avatar = Avatar.new({ userId = entry.hostUserId, size = 44, ring = "gold", role = "Host" })
	avatar.Instance.AnchorPoint = Vector2.new(0, 0.5)
	avatar.Instance.Position = UDim2.new(0, 14, 0.5, 0)

	local card: Frame = Create("Frame", {
		Name = "Room",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, 72),
		LayoutOrder = layoutOrder,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(2),
			Chunky.rim(),
			avatar.Instance,
			Create("Frame", {
				Name = "Text",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(72, 0),
				Size = UDim2.new(1, -72 - 200, 1, 0),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						2,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					Style.text("BodyStrong", entry.name, {
						Name = "RoomName",
						LayoutOrder = 1,
						Size = UDim2.new(1, 0, 0, 20),
						AutomaticSize = Enum.AutomaticSize.None,
						TextTruncate = Enum.TextTruncate.AtEnd,
					}),
					Style.text("Meta", `@{entry.hostName} · {if env then env.displayName else "Room"}`, {
						LayoutOrder = 2,
						Size = UDim2.new(1, 0, 0, 18),
						AutomaticSize = Enum.AutomaticSize.None,
						TextTruncate = Enum.TextTruncate.AtEnd,
					}),
				},
			}),
			Create("Frame", {
				Name = "Right",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -14, 0.5, 0),
				Size = UDim2.fromOffset(0, 40),
				AutomaticSize = Enum.AutomaticSize.X,
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						Theme.Space.M,
						Enum.HorizontalAlignment.Right,
						Enum.VerticalAlignment.Center
					),
					Chip.new({
						text = `{entry.players}/{entry.maxPlayers}`,
						tone = if full then "danger" else "neutral",
						icon = "users",
						layoutOrder = 1,
					}).Instance,
					join.Instance,
				},
			}),
		},
	})
	return card
end

---------------------------------------------------------------- panels
export type Browser = {
	games: Panel.Panel,
	rooms: Panel.Panel,
	openGames: () -> (),
	browse: () -> (), -- straight to the rooms while there is only one game
	CreateRequested: Signal.Signal<>,
}

local CREATE = { text = "Create", art = "create" } -- beside the close button

function BrowserPanels.new(host): Browser
	local createRequested = Signal.new()

	-------------------------------------------- Games
	local games = Panel.new({
		title = "Games",
		art = "servers",
		subtitle = "Pick a game, then a room to join.",
		action = CREATE,
		width = 560,
		maxHeight = 560,
	})
	local cards = {}
	local order = {}
	for id in Activities.byId do
		table.insert(order, id)
	end
	table.sort(order)
	for i, id in order do
		local card = gameCard(Activities.byId[id], i)
		cards[id] = card
		card.Instance.Parent = games.Body
	end
	local gamesError, gamesErrorActions =
		notice("triangle-alert", "Couldn't load live counts", "Check back in a moment.", 100)
	gamesError.Visible = false
	gamesError.Parent = games.Body
	local gamesRetry = Button.new({ text = "Try again", variant = "secondary" })
	gamesRetry.Instance.Parent = gamesErrorActions

	local function loadGames()
		local result = NetClient.invoke("Room_Games")
		if result == nil then
			return -- rate limited; the next refresh tries again
		end
		gamesError.Visible = not result.ok
		if result.ok then
			for _, summary in result.games do
				local card = cards[summary.activityId]
				if card then
					card.setStats(summary.rooms, summary.players)
				end
			end
		end
	end
	gamesRetry.Activated:Connect(function()
		task.spawn(loadGames)
	end)

	-------------------------------------------- Rooms
	local rooms = Panel.new({
		title = "Rooms",
		art = "servers",
		width = 600,
		maxHeight = 620,
		showBack = true,
		action = CREATE,
	})
	for _, panel in { games, rooms } do
		panel.ActionActivated:Connect(function()
			createRequested:Fire()
		end)
	end
	local search = SearchField.new({ placeholder = "Search rooms by name or host", layoutOrder = 1 })
	search.Instance.Parent = rooms.Body
	local status = Style.text("Meta", "", { Name = "Status", LayoutOrder = 2 })
	status.Parent = rooms.Body
	local list: Frame = Create("Frame", {
		Name = "List",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Children = { Style.list(Enum.FillDirection.Vertical, Theme.Space.S) },
	})
	list.Parent = rooms.Body
	local keep = { [list:FindFirstChildOfClass("UIListLayout")] = true }

	local currentActivity: string? = nil
	local entries: { any }? = nil
	local currentRoomId = ""
	local loadError: string? = nil
	local joining = false
	local reload: () -> ()

	local function onJoin(entry, button)
		if joining then
			return
		end
		joining = true
		button:setLoading(true)
		local result = NetClient.invoke("Room_Join", entry.id)
		if result and result.ok then
			button:setText("Taking you there")
			return -- the teleport follows
		end
		joining = false
		button:setLoading(false)
		Toast.show(if result then result.message else "Too many requests. Wait a moment.", "error", 4)
	end
	NetClient.on("Teleport_Failed", function()
		joining = false
	end)

	local function render()
		clear(list, keep)
		if entries == nil then
			if loadError then
				local box, actions = notice("triangle-alert", "Couldn't load rooms", loadError, 1)
				local retry = Button.new({ text = "Try again", variant = "secondary" })
				retry.Instance.Parent = actions
				retry.Activated:Connect(function()
					reload()
				end)
				box.Parent = list
			else
				for i = 1, 3 do
					Skeleton.new(UDim2.new(1, 0, 0, 72), Theme.Radius.Card, i).Parent = list
				end
			end
			status.Text = ""
			return
		end

		local query = string.lower(search:getText())
		local shown = 0
		for i, entry in entries do
			local matches = query == ""
				or string.find(string.lower(entry.name), query, 1, true) ~= nil
				or string.find(string.lower(entry.hostName), query, 1, true) ~= nil
			if matches then
				shown += 1
				roomCard(entry, i, entry.id == currentRoomId, onJoin).Parent = list
			end
		end

		local total = #entries
		status.Text = `{plural(total, "open room", "open rooms")} · updates every {REFRESH_SECONDS}s`
		if total == 0 then
			local box, actions = notice(
				"armchair",
				"No open rooms yet",
				"Start one and you'll be the host. Others will see it here.",
				1
			)
			local create = Button.new({ text = "Create a room", variant = "primary", art = "create" })
			create.Instance.Parent = actions
			create.Activated:Connect(function()
				createRequested:Fire()
			end)
			box.Parent = list
		elseif shown == 0 then
			notice("search", "No rooms match", `Nothing matches "{search:getText()}".`, 1).Parent = list
		end
	end

	local loadToken = 0
	local function loadRooms()
		local activityId = currentActivity
		if not activityId then
			return
		end
		loadToken += 1
		local token = loadToken
		local result = NetClient.invoke("Room_List", activityId)
		if token ~= loadToken or currentActivity ~= activityId then
			return -- a newer load or another game took over
		end
		if result == nil then
			return -- rate limited; keep what is shown
		end
		if result.ok then
			entries = result.rooms
			currentRoomId = result.currentRoomId or ""
			loadError = nil
		elseif entries == nil then
			loadError = result.message
		end
		render()
	end
	reload = function()
		loadError = nil
		render()
		task.spawn(loadRooms)
	end

	search.Changed:Connect(function()
		if entries then
			render()
		end
	end)

	local function openRooms(activityId: string)
		local activity = Activities.byId[activityId]
		currentActivity = activityId
		entries = nil
		loadError = nil
		search:setText("")
		rooms:setTitle(activity.displayName, "Public rooms, busiest first.")
		render()
		host.show(rooms)
		task.spawn(loadRooms)
	end

	for id, card in cards do
		card.Activated:Connect(function()
			openRooms(id)
		end)
	end
	rooms.Back:Connect(function()
		host.show(games)
		task.spawn(loadGames)
	end)

	-- Refresh whichever screen is open.
	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			if rooms:isOpen() then
				task.spawn(loadRooms)
			elseif games:isOpen() then
				task.spawn(loadGames)
			end
		end
	end)

	return {
		games = games,
		rooms = rooms,
		openGames = function()
			host.show(games)
			task.spawn(loadGames)
		end,
		browse = function()
			if #order == 1 then
				openRooms(order[1])
			else
				host.show(games)
				task.spawn(loadGames)
			end
		end,
		CreateRequested = createRequested,
	}
end

return BrowserPanels
