--!nonstrict
-- The server list: every public server, busiest first, with a search box, two filters
-- (what is going on there, and the language) and a Join box on each card.
-- Refreshes on its own every REFRESH_SECONDS while open. Data comes from the server
-- (Room_List); joining is a server request (Room_Join).

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Games = require(ReplicatedStorage.Shared.Config.Games)
local ServerList = require(ReplicatedStorage.Shared.Room.ServerList)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local Dropdown = require(script.Parent.Parent.Components.Dropdown)
local SearchField = require(script.Parent.Parent.Components.SearchField)
local ServerCard = require(script.Parent.Parent.Components.ServerCard)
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

---------------------------------------------------------------- filters
local function showOptions(): { Dropdown.Option }
	local options = {
		{ value = ServerList.ANY, label = "All servers", icon = "layout-grid" },
		{ value = ServerList.NEW, label = "New servers", icon = "sparkles" },
		{ value = ServerList.CHATTING, label = "Just chatting", icon = "message-circle" },
	}
	for _, entry in Games.list do
		table.insert(
			options,
			{ value = ServerList.GAME .. entry.id, label = `Playing {entry.name}`, icon = "star" }
		)
	end
	for _, id in Environments.order do
		table.insert(options, {
			value = ServerList.MAP .. id,
			label = `Room: {Environments.byId[id].displayName}`,
			icon = "armchair",
		})
	end
	return options
end

local function languageOptions(): { Dropdown.Option }
	local options = { { value = ServerList.ANY, label = "Any language" } }
	for _, language in ServerList.languages do
		table.insert(options, { value = language.code, label = `{language.flag}  {language.name}` })
	end
	return options
end

---------------------------------------------------------------- panel
export type Browser = {
	panel: Panel.Panel,
	open: () -> (),
	CreateRequested: Signal.Signal<>,
}

local WIDTH = 740
local LANGUAGE_W = 190

function BrowserPanels.new(host): Browser
	local createRequested = Signal.new()

	local panel = Panel.new({
		title = "Servers",
		subtitle = "Public servers, busiest first.",
		art = "servers",
		width = WIDTH,
		maxHeight = 720,
		action = { text = "Create", art = "create" }, -- beside the close button
	})
	panel.ActionActivated:Connect(function()
		createRequested:Fire()
	end)

	local search = SearchField.new({ placeholder = "Search servers or hosts...", layoutOrder = 1 })
	search.Instance.Parent = panel.Body

	local show = Dropdown.new({ options = showOptions(), selected = ServerList.ANY, layoutOrder = 1 })
	show.Instance.Size = UDim2.new(1, -LANGUAGE_W - Theme.Space.S, 0, Theme.Size.ControlHeight)
	local language = Dropdown.new({
		options = languageOptions(),
		selected = ServerList.ANY,
		width = LANGUAGE_W,
		layoutOrder = 2,
	})
	Create("Frame", {
		Name = "Filters",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.Size.ControlHeight),
		LayoutOrder = 2,
		Children = {
			Style.list(Enum.FillDirection.Horizontal, Theme.Space.S),
			show.Instance,
			language.Instance,
		},
		Parent = panel.Body,
	})

	local status = Style.text("Meta", "", { Name = "Status", LayoutOrder = 3 })
	status.Parent = panel.Body
	local list: Frame = Create("Frame", {
		Name = "List",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 4,
		Children = {
			Style.list(Enum.FillDirection.Vertical, Theme.Space.M),
			-- Room for two cards at least, so the panel doesn't jump while you filter.
			Create("UISizeConstraint", { MinSize = Vector2.new(0, ServerCard.HEIGHT * 2 + Theme.Space.M) }),
		},
	})
	list.Parent = panel.Body
	local keep = { [list:FindFirstChildOfClass("UIListLayout")] = true }

	local entries: { any }? = nil
	local currentRoomId = ""
	local loadError: string? = nil
	local joining = false
	local drawn = "" -- what the list shows now, to leave it alone while nothing changed
	local reload: () -> ()
	local render: () -> ()

	local function onJoin(entry, card)
		if joining then
			return
		end
		joining = true
		card:setJoining(true)
		local result = NetClient.invoke("Room_Join", entry.id)
		if result and result.ok then
			return -- the teleport follows
		end
		joining = false
		card:setJoining(false)
		Toast.show(if result then result.message else "Too many requests. Wait a moment.", "error", 4)
	end
	NetClient.on("Teleport_Failed", function()
		if joining then
			joining = false
			drawn = ""
			render()
		end
	end)

	render = function()
		if joining then
			return -- keep the card that says "Joining"
		end
		local now = Workspace:GetServerTimeNow()
		local fresh = {}
		for i, entry in (entries or {}) :: { any } do
			fresh[i] = ServerList.isNew(entry.createdAt, now)
		end
		local signature = HttpService:JSONEncode({
			(entries or tostring(loadError)) :: any,
			fresh,
			currentRoomId,
			search:getText(),
			show:get(),
			language:get(),
		})
		if signature == drawn then
			return
		end
		drawn = signature
		clear(list, keep)
		if entries == nil then
			if loadError then
				local box, actions = notice("triangle-alert", "Couldn't load servers", loadError, 1)
				local retry = Button.new({ text = "Try again", variant = "secondary" })
				retry.Instance.Parent = actions
				retry.Activated:Connect(function()
					reload()
				end)
				box.Parent = list
			else
				for i = 1, 3 do
					Skeleton.new(UDim2.new(1, 0, 0, ServerCard.HEIGHT), Theme.Radius.Card, i).Parent = list
				end
			end
			status.Text = ""
			return
		end

		local shown = 0
		for i, entry in entries do
			if ServerList.matches(entry, search:getText(), show:get(), language:get(), now) then
				shown += 1
				local card = ServerCard.new({
					entry = entry,
					isHere = entry.id == currentRoomId,
					isNew = fresh[i],
					layoutOrder = i,
				})
				card.Join:Connect(function()
					onJoin(entry, card)
				end)
				card.Instance.Parent = list
			end
		end

		local total = #entries
		local count = plural(total, "open server", "open servers")
		status.Text =
			`{if shown == total then count else `{shown} of {count}`} · updates every {REFRESH_SECONDS}s`
		if total == 0 then
			local box, actions = notice(
				"armchair",
				"No open servers yet",
				"Start one and you'll be the host. Others will see it here.",
				1
			)
			local create = Button.new({ text = "Create a server", variant = "primary", art = "create" })
			create.Instance.Parent = actions
			create.Activated:Connect(function()
				createRequested:Fire()
			end)
			box.Parent = list
		elseif shown == 0 then
			local box, actions = notice("search", "No servers match", "Try another search or filter.", 1)
			local reset = Button.new({ text = "Show all servers", variant = "secondary" })
			reset.Instance.Parent = actions
			reset.Activated:Connect(function()
				search:setText("")
				show:set(ServerList.ANY)
				language:set(ServerList.ANY)
				render()
			end)
			box.Parent = list
		end
	end

	local loadToken = 0
	local function load()
		loadToken += 1
		local token = loadToken
		local result = NetClient.invoke("Room_List")
		if token ~= loadToken then
			return -- a newer load took over
		end
		if result == nil then
			return -- rate limited; keep what is shown
		end
		if result.ok then
			entries = result.rooms
			for _, entry in result.rooms do
				entry.updatedAt = nil -- changes on every heartbeat, and nothing here shows it
			end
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
		task.spawn(load)
	end

	for _, control in { search, show, language } do
		control.Changed:Connect(function()
			if entries then
				render()
			end
		end)
	end
	-- An open option list must not outlive the panel (closed with a gamepad, say).
	host.Changed:Connect(function(current)
		if current ~= panel then
			show:close()
			language:close()
		end
	end)

	task.spawn(function()
		while true do
			task.wait(REFRESH_SECONDS)
			if panel:isOpen() then
				task.spawn(load)
			end
		end
	end)

	return {
		panel = panel,
		open = function()
			search:setText("")
			show:set(ServerList.ANY)
			language:set(ServerList.ANY)
			host.show(panel)
			reload()
		end,
		CreateRequested = createRequested,
	}
end

return BrowserPanels
