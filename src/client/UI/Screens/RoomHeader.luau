--!nonstrict
-- Room header at the top centre (the references' room title block):
--   "Room name"
--   Code K7M2QA · Seat 3 · 4/9 at the table · 2/16 in the audience
--   [Leave]  [Take a table seat | Back to audience]  [host avatar  crown  host name]
-- Everything shown is live. Moving is a request; the server decides and the header
-- updates only when the server has moved you.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Button = require(script.Parent.Parent.Components.Button)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Tooltip = require(script.Parent.Parent.Components.Tooltip)
local Toast = require(script.Parent.Parent.Components.Toast)

export type Options = {
	folder: Instance, -- ReplicatedStorage.HR_Room
	fallbackName: string, -- shown when the room has no name (Studio)
	tableSeats: { BasePart },
	audienceSpots: { BasePart },
	hostSeat: number,
}

local REFUSED_TEXT = {
	Taken = "Someone just took that seat.",
	HostOnly = "That seat is the host's.",
	Full = "No free seats right now.",
	Invalid = "That seat isn't available.",
}

local PENDING_TIMEOUT = 4

local RoomHeader = {}

local function attr(folder: Instance, name: string, default: any): any
	local value = folder:GetAttribute(name)
	return if value == nil then default else value
end

function RoomHeader.new(options: Options)
	local player = Players.LocalPlayer
	local folder = options.folder

	local title = Style.text("Heading", "", {
		Name = "Title",
		LayoutOrder = 1,
		TextColor3 = Theme.Color.Text,
		TextStrokeTransparency = 0.6,
	})
	local meta = Style.text("Meta", "", {
		Name = "Meta",
		LayoutOrder = 2,
		TextColor3 = Theme.Color.Text,
		TextTransparency = 0.15,
		TextStrokeTransparency = 0.7,
		RichText = true,
	})

	local leave = Button.new({ text = "Leave", variant = "danger", icon = "door-open", layoutOrder = 1 })
	Tooltip.attach(leave.Instance, "Back to the Lounge")
	local toTable =
		Button.new({ text = "Take a table seat", variant = "primary", icon = "armchair", layoutOrder = 2 })
	Tooltip.attach(toTable.Instance, "Or tap any free chair")
	local toAudience =
		Button.new({ text = "Back to audience", variant = "secondary", icon = "users", layoutOrder = 3 })

	local hostAvatar = Avatar.new({ userId = 1, size = 32, ring = "gold", layoutOrder = 1 })
	local hostName = Style.text("BodyStrong", "", { Name = "HostName", LayoutOrder = 3 })
	local hostPill: Frame = Create("Frame", {
		Name = "Host",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Size = UDim2.fromOffset(0, Theme.Size.ControlHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 4,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.stroke(Theme.Color.Line),
			Style.padding(0, 14, 0, 4),
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			hostAvatar.Instance,
			Style.icon("crown", 16, Theme.Color.Gold, { LayoutOrder = 2 }),
			hostName,
		},
	})
	Tooltip.attach(hostPill, "Room host")

	local actions: Frame = Create("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, Theme.Size.ControlHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 3,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
			leave.Instance,
			toTable.Instance,
			toAudience.Instance,
			hostPill,
		},
	})

	local root: Frame = Create("Frame", {
		Name = "RoomHeader",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		-- Centred in the space left of the chat column.
		Position = UDim2.new(0.5, -196, 0, Theme.Space.S),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center),
			title,
			meta,
			actions,
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(root)

	local pending = false
	local pendingToken = 0
	local leaving = false

	local function count(list: { BasePart }): number
		local n = 0
		for _, seat in list do
			local owner = seat:GetAttribute("HR_OccupantUserId")
			if type(owner) == "number" and owner ~= 0 then
				n += 1
			end
		end
		return n
	end

	local function tableOpenForMe(): boolean
		local isHost = attr(folder, "HostUserId", 0) == player.UserId
		for index, seat in options.tableSeats do
			local owner = seat:GetAttribute("HR_OccupantUserId")
			local free = not (type(owner) == "number" and owner ~= 0)
			if free and (index ~= options.hostSeat or isHost) then
				return true
			end
		end
		return false
	end

	local function refresh()
		local name = attr(folder, "RoomName", "")
		title.Text = `"{if name ~= "" then name else options.fallbackName}"`

		local parts = {}
		local code = attr(folder, "JoinCode", "")
		if code ~= "" then
			local lock = if attr(folder, "Private", false) then "Private · " else ""
			table.insert(parts, `{lock}Code <b>{code}</b>`)
		end
		local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
		if spot then
			if spot.kind == "table" and spot.index == options.hostSeat then
				table.insert(parts, "Host seat")
			elseif spot.kind == "table" then
				table.insert(parts, `Seat {spot.index}`)
			else
				table.insert(parts, `Audience {spot.index}`)
			end
		end
		table.insert(parts, `{count(options.tableSeats)}/{#options.tableSeats} at the table`)
		table.insert(parts, `{count(options.audienceSpots)}/{#options.audienceSpots} watching`)
		meta.Text = table.concat(parts, "  ·  ")

		local hostId = attr(folder, "HostUserId", 0)
		hostPill.Visible = hostId ~= 0
		if hostId ~= 0 then
			hostAvatar:setUserId(hostId)
			local host = Players:GetPlayerByUserId(hostId)
			hostName.Text = if host then host.DisplayName else "Host (away)"
		end

		local atTable = spot ~= nil and spot.kind == "table"
		toTable.Instance.Visible = not atTable
		toAudience.Instance.Visible = atTable
		toTable:setDisabled(not tableOpenForMe() and not pending)
		toAudience:setDisabled(count(options.audienceSpots) >= #options.audienceSpots and not pending)
		toTable:setLoading(pending and not atTable)
		toAudience:setLoading(pending and atTable)
	end

	local function request(kind: Seating.Kind)
		if pending then
			return
		end
		pending = true
		pendingToken += 1
		local token = pendingToken
		refresh()
		NetClient.fire("Seat_Request", { kind = kind })
		task.delay(PENDING_TIMEOUT, function()
			if pending and token == pendingToken then
				pending = false
				refresh()
			end
		end)
	end

	toTable.Activated:Connect(function()
		request("table")
	end)
	toAudience.Activated:Connect(function()
		request("audience")
	end)
	leave.Activated:Connect(function()
		if leaving then
			return
		end
		leaving = true
		leave:setLoading(true)
		NetClient.fire("Room_Leave")
	end)
	NetClient.on("Teleport_Failed", function()
		leaving = false
		leave:setLoading(false)
	end)

	player:GetAttributeChangedSignal("HR_Spot"):Connect(function()
		pending = false
		refresh()
	end)
	NetClient.on("Seat_Refused", function(reason: string)
		pending = false
		refresh()
		Toast.show(REFUSED_TEXT[reason] or "You can't move there right now.", "error", 3)
	end)
	for _, list in { options.tableSeats, options.audienceSpots } do
		for _, seat in list do
			seat:GetAttributeChangedSignal("HR_OccupantUserId"):Connect(refresh)
		end
	end
	for _, name in { "RoomName", "JoinCode", "Private", "HostUserId" } do
		folder:GetAttributeChangedSignal(name):Connect(refresh)
	end
	Players.PlayerAdded:Connect(refresh)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)
	refresh()

	return { Instance = root }
end

return RoomHeader
