--!nonstrict
-- Bottom seat bar in a room (the references' seat bar):
--   [your spot]  |  [table taken/9]  [audience taken/16]  |  [Take a table seat | Back to audience]
-- Everything shown is live: counts follow the seats' HR_OccupantUserId attributes and
-- "your spot" follows the server-set HR_Spot attribute. Moving is a request; the server
-- decides and the bar only updates when the server has moved you.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Icons = require(script.Parent.Parent.Core.Icons)
local Button = require(script.Parent.Parent.Components.Button)
local Tooltip = require(script.Parent.Parent.Components.Tooltip)
local Toast = require(script.Parent.Parent.Components.Toast)

export type Options = {
	tableSeats: { BasePart }, -- by index
	audienceSpots: { BasePart }, -- by index
	hostSeat: number,
	hostUserId: () -> number,
}

local REFUSED_TEXT = {
	Taken = "Someone just took that seat.",
	HostOnly = "That seat is the host's.",
	Full = "No free seats right now.",
	Invalid = "That seat isn't available.",
}

local PENDING_TIMEOUT = 4

local SeatBar = {}

local function divider(order: number): Frame
	return Create("Frame", {
		Name = "Divider",
		BackgroundColor3 = Theme.Color.Line,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(1, 24),
		LayoutOrder = order,
	})
end

local function stat(icon: string, order: number)
	local label = Style.text("BodyStrong", "0", { Name = "Value", LayoutOrder = 2 })
	local frame: Frame = Create("Frame", {
		Name = "Stat",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 32),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.icon(icon, 18, Theme.Color.TextMuted, { LayoutOrder = 1 }),
			label,
		},
	})
	return frame, label
end

function SeatBar.new(options: Options)
	local player = Players.LocalPlayer

	local spotIcon = Style.icon("armchair", 20, Theme.Color.Gold, { LayoutOrder = 1 })
	local spotLabel = Style.text("BodyStrong", "", { Name = "Spot", LayoutOrder = 2 })
	local spotFrame: Frame = Create("Frame", {
		Name = "YourSpot",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 32),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				8,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.padding(0, 0, 0, 4),
			spotIcon,
			spotLabel,
		},
	})

	local tableStat, tableValue = stat("armchair", 3)
	local audienceStat, audienceValue = stat("users", 4)
	Tooltip.attach(tableStat, "Table seats taken. Tap a free seat to sit there.")
	Tooltip.attach(audienceStat, "Audience spots taken")

	local toTable =
		Button.new({ text = "Take a table seat", variant = "primary", icon = "armchair", layoutOrder = 6 })
	local toAudience =
		Button.new({ text = "Back to audience", variant = "secondary", icon = "users", layoutOrder = 7 })
	local leave = Button.new({ text = "Leave", variant = "danger", icon = "door-open", layoutOrder = 9 })
	Tooltip.attach(leave.Instance, "Back to the Lounge")

	local root: Frame = Create("Frame", {
		Name = "SeatBar",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Theme.Space.L),
		Size = UDim2.fromOffset(0, 56),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(Theme.Color.Line),
			Style.padding(0, Theme.Space.S, 0, Theme.Space.M),
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.M,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
			spotFrame,
			divider(2),
			tableStat,
			audienceStat,
			divider(5),
			toTable.Instance,
			toAudience.Instance,
			divider(8),
			leave.Instance,
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(root)

	local pending = false
	local pendingToken = 0

	local function freeCounts(): (number, number, boolean)
		local takenTable, takenAudience = 0, 0
		local freeForMe = 0
		local isHost = options.hostUserId() == player.UserId
		for index, seat in options.tableSeats do
			local owner = seat:GetAttribute("HR_OccupantUserId")
			if type(owner) == "number" and owner ~= 0 then
				takenTable += 1
			elseif index ~= options.hostSeat or isHost then
				freeForMe += 1
			end
		end
		for _, seat in options.audienceSpots do
			local owner = seat:GetAttribute("HR_OccupantUserId")
			if type(owner) == "number" and owner ~= 0 then
				takenAudience += 1
			end
		end
		return takenTable, takenAudience, freeForMe > 0
	end

	local function refresh()
		local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
		local takenTable, takenAudience, tableOpen = freeCounts()
		tableValue.Text = `{takenTable}/{#options.tableSeats}`
		audienceValue.Text = `{takenAudience}/{#options.audienceSpots}`

		local atTable = spot ~= nil and spot.kind == "table"
		spotFrame.Visible = spot ~= nil
		if spot then
			if atTable and spot.index == options.hostSeat then
				spotLabel.Text = "Host seat"
				Icons.apply(spotIcon, "crown")
			elseif atTable then
				spotLabel.Text = `Seat {spot.index}`
				Icons.apply(spotIcon, "armchair")
			else
				spotLabel.Text = `Audience {spot.index}`
				Icons.apply(spotIcon, "users")
			end
		end

		toTable.Instance.Visible = not atTable
		toAudience.Instance.Visible = atTable
		toTable:setDisabled(not tableOpen and not pending)
		toAudience:setDisabled(takenAudience >= #options.audienceSpots and not pending)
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

	local leaving = false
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
	refresh()

	return { Instance = root }
end

return SeatBar
