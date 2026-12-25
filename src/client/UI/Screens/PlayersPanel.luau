--!nonstrict
-- Players panel (opened from the players count in the top bar), like the reference:
--   Players · "3 seated · 5 in the audience" · search
--   Seated  : cards with picture, name, seat
--   Audience: cards with picture, name; raised hands first, longest wait at the front,
--             each with a running clock
-- Clicking a card opens that player's profile card (Change seat, host controls...).
-- In the menu it simply lists everyone here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local RaisedHands = require(ReplicatedStorage.Shared.Room.RaisedHands)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Interact = require(script.Parent.Parent.Core.Interact)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Motion = require(script.Parent.Parent.Core.Motion)
local Panel = require(script.Parent.Parent.Components.Panel)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local SearchField = require(script.Parent.Parent.Components.SearchField)
local ProfileCard = require(script.Parent.ProfileCard)
local PanelHost = require(script.Parent.PanelHost)
local SeatPicker = require(script.Parent.SeatPicker)
local RoomContext = require(script.Parent.Parent.Parent.Controllers.RoomContext)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

local PlayersPanel = {}

local CARD_W, CARD_H = 104, 128

function PlayersPanel.new(): Panel.Panel
	local panel =
		Panel.new({ title = "Players", subtitle = "", art = "players", width = 480, maxHeight = 640 })
	SeatPicker.backTo = panel

	local search = SearchField.new({ placeholder = "Search players", layoutOrder = 1 })
	search.Instance.Parent = panel.Body

	local avatars: { [number]: any } = {}
	local clocks: { { label: TextLabel, at: number } } = {} -- the waiting line's timers

	local function tick()
		local now = workspace:GetServerTimeNow()
		for _, clock in clocks do
			clock.label.Text = RaisedHands.clock(now - clock.at)
		end
	end

	local function section(name: string, order: number): (Frame, TextLabel, Frame)
		local label = Style.text("BodyStrong", name, { Name = "Label", LayoutOrder = 1 })
		local grid: Frame = Create("Frame", {
			Name = "Grid",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Children = {
				Create("UIGridLayout", {
					CellSize = UDim2.fromOffset(CARD_W, CARD_H),
					CellPadding = UDim2.fromOffset(10, 10),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
		})
		local empty =
			Style.text("Meta", "No one's here yet.", { Name = "Empty", LayoutOrder = 3, Visible = false })
		local holder: Frame = Create("Frame", {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = order,
			Children = {
				Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Left),
				label,
				grid,
				empty,
			},
			Parent = panel.Body,
		})
		return holder, label, grid, empty
	end

	local seatedHolder, seatedLabel, seatedGrid, seatedEmpty = section("Seated", 2)
	local audienceHolder, audienceLabel, audienceGrid, audienceEmpty = section("Audience", 3)

	local function card(
		player: Player,
		detail: string,
		order: number,
		isHost: boolean,
		handAt: number?
	): TextButton
		local avatar = Avatar.new({
			userId = player.UserId,
			size = 64,
			role = if isHost then "Host" elseif RoomContext.isMod(player) then "Mod" else nil,
			layoutOrder = 1,
			frame = true,
		})
		avatar:setVoiceLevel(VoiceController.level(player.UserId))
		avatar:setMuted(
			VoiceController.isMuted(player.UserId) or VoiceController.isLocallyMuted(player.UserId),
			VoiceController.isMutedByStaff(player.UserId)
		)
		avatars[player.UserId] = avatar
		local footer: GuiObject
		if handAt then
			local label = Style.text("BodyStrong", "", { LayoutOrder = 2, TextColor3 = Theme.Color.GoldSoft })
			table.insert(clocks, { label = label, at = handAt })
			footer = Create("Frame", {
				Name = "Waiting",
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(0, 18),
				AutomaticSize = Enum.AutomaticSize.X,
				LayoutOrder = 3,
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						4,
						Enum.HorizontalAlignment.Center,
						Enum.VerticalAlignment.Center
					),
					Style.art("hand", 18, { LayoutOrder = 1 }),
					label,
				},
			})
		else
			footer = Style.text("Meta", detail, { LayoutOrder = 3 })
		end
		local button: TextButton = Create("TextButton", {
			Name = player.Name,
			Text = "",
			AutoButtonColor = false,
			LayoutOrder = order,
			BackgroundColor3 = Theme.Color.Card,
			Children = {
				Style.corner(Theme.Radius.Card),
				Chunky.outline(2),
				Chunky.rim(if isHost then Theme.Color.Gold elseif handAt then Theme.Color.Danger else nil),
				Style.padding(10, 6, 8, 6),
				Style.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Center),
				avatar.Instance,
				Style.text("BodyStrong", player.DisplayName, {
					LayoutOrder = 2,
					AutomaticSize = Enum.AutomaticSize.None,
					Size = UDim2.new(1, 0, 0, 18),
					TextXAlignment = Enum.TextXAlignment.Center,
					TextTruncate = Enum.TextTruncate.AtEnd,
					TextColor3 = if isHost then Theme.Color.Gold else Theme.Color.Text,
				}),
				footer,
			},
		})
		Interact.attach(button, {
			hover = function(v)
				Motion.play(
					button,
					"Hover",
					{ BackgroundColor3 = if v then Theme.Color.CardHover else Theme.Color.Card }
				)
			end,
		})
		button.Activated:Connect(function()
			ProfileCard.open(player.UserId, button)
		end)
		return button
	end

	local function render()
		table.clear(avatars)
		table.clear(clocks)
		for _, grid in { seatedGrid, audienceGrid } do
			for _, child in grid:GetChildren() do
				if child:IsA("GuiObject") then
					child:Destroy()
				end
			end
		end
		local query = string.lower(search:getText())
		local context = RoomContext.get()
		local hostId = RoomContext.hostUserId()
		local hands: { RaisedHands.Hand } = {}
		for _, player in Players:GetPlayers() do
			local at = player:GetAttribute(RaisedHands.ATTRIBUTE)
			if type(at) == "number" then
				table.insert(hands, { userId = player.UserId, at = at })
			end
		end
		local line: { [number]: { place: number, at: number } } = {}
		for place, hand in RaisedHands.sort(hands) do
			line[hand.userId] = { place = place, at = hand.at }
		end
		local seated, watching = 0, 0
		local list = Players:GetPlayers()
		table.sort(list, function(a, b)
			return string.lower(a.DisplayName) < string.lower(b.DisplayName)
		end)
		for _, player in list do
			local matches = query == ""
				or string.find(string.lower(player.DisplayName), query, 1, true) ~= nil
				or string.find(string.lower(player.Name), query, 1, true) ~= nil
			local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
			local isHost = player.UserId == hostId
			if context and spot and spot.kind == "table" then
				seated += 1
				if matches then
					local detail = if spot.index == context.hostSeat then "Host seat" else `Seat {spot.index}`
					card(player, detail, spot.index, isHost).Parent = seatedGrid
				end
			else
				watching += 1
				if matches then
					local detail = if context then "Watching" else "In the menu"
					local waiting = line[player.UserId]
					local order = if waiting then waiting.place else 100 + watching
					card(player, detail, order, isHost, if waiting then waiting.at else nil).Parent =
						audienceGrid
				end
			end
		end
		if context then
			panel:setTitle("Players", `{seated} seated · {watching} in the audience`)
			seatedHolder.Visible = true
			seatedLabel.Text = `Seated ({seated})`
			local up = #hands
			audienceLabel.Text = `Audience ({watching})`
				.. (if up == 0 then "" elseif up == 1 then " · 1 hand up" else ` · {up} hands up`)
		else
			panel:setTitle("Players", `{#list} here`)
			seatedHolder.Visible = false
			audienceLabel.Text = `In the menu ({#list})`
		end
		seatedEmpty.Visible = #seatedGrid:GetChildren() <= 1
		audienceEmpty.Visible = #audienceGrid:GetChildren() <= 1
		audienceHolder.Visible = true
		tick()
	end

	local scheduled = false
	local function schedule()
		if scheduled then
			return
		end
		scheduled = true
		task.defer(function()
			scheduled = false
			if PanelHost.current() == panel then
				render()
			end
		end)
	end

	local function watchPlayer(player: Player)
		for _, name in { "HR_Spot", "HR_Mod", RaisedHands.ATTRIBUTE } do
			player:GetAttributeChangedSignal(name):Connect(schedule)
		end
	end
	Players.PlayerAdded:Connect(function(player)
		watchPlayer(player)
		schedule()
	end)
	Players.PlayerRemoving:Connect(schedule)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	search.Changed:Connect(schedule)
	local ticking: thread? = nil
	PanelHost.Changed:Connect(function(open)
		if ticking then
			task.cancel(ticking)
			ticking = nil
		end
		if open == panel then
			render()
			ticking = task.spawn(function()
				while true do
					task.wait(1)
					tick()
				end
			end)
		end
	end)
	local function watchHost(context: RoomContext.Context)
		context.folder:GetAttributeChangedSignal("HostUserId"):Connect(schedule)
	end
	local ready = RoomContext.get()
	if ready then
		watchHost(ready)
	else
		RoomContext.Ready:Connect(watchHost)
	end
	VoiceController.LevelChanged:Connect(function(userId, level)
		local avatar = avatars[userId]
		if avatar then
			avatar:setVoiceLevel(level)
		end
	end)
	VoiceController.MuteChanged:Connect(function(userId)
		local avatar = avatars[userId]
		if avatar then
			avatar:setMuted(
				VoiceController.isMuted(userId) or VoiceController.isLocallyMuted(userId),
				VoiceController.isMutedByStaff(userId)
			)
		end
	end)

	return panel
end

return PlayersPanel
