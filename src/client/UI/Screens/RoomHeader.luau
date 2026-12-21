--!nonstrict
-- Room header at the top centre (the references' room title block):
--   [host avatar] crown Room name                              | [Take a table seat] [Leave]
--                 Hosted by X · Code K7M2QA · 4/9 seated · 2/16 watching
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
local ProfileCard = require(script.Parent.ProfileCard)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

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

	-- One dark bar, centred over the room:
	-- [host avatar] [crown Room name / Hosted by X · Code · seated · watching] | [move] [Leave]
	local hostAvatar = Avatar.new({ userId = 1, size = 40, layoutOrder = 1 })
	Tooltip.attach(hostAvatar.Instance, "Room host")

	local title = Style.text("Heading", "", {
		Name = "Title",
		LayoutOrder = 2,
		TextSize = 18,
		TextColor3 = Theme.Color.Text,
	})
	local meta = Style.text("Meta", "", {
		Name = "Meta",
		LayoutOrder = 2,
		TextColor3 = Theme.Color.TextMuted,
		RichText = true,
	})
	local titleRow: Frame = Create("Frame", {
		Name = "TitleRow",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.icon("crown", 16, Theme.Color.Gold, { LayoutOrder = 1 }),
			title,
		},
	})
	local info: Frame = Create("Frame", {
		Name = "Info",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		LayoutOrder = 2,
		Children = {
			Style.list(
				Enum.FillDirection.Vertical,
				2,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			titleRow,
			meta,
		},
	})

	local divider: Frame = Create("Frame", {
		Name = "Divider",
		BackgroundColor3 = Theme.Color.Line,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(1, 32),
		LayoutOrder = 3,
	})

	local toTable =
		Button.new({ text = "Take a table seat", variant = "primary", icon = "armchair", layoutOrder = 4 })
	Tooltip.attach(toTable.Instance, "Or tap any free chair")
	local toAudience =
		Button.new({ text = "Back to audience", variant = "secondary", icon = "users", layoutOrder = 5 })
	local leave = Button.new({ text = "Leave", variant = "danger", icon = "door-open", layoutOrder = 6 })
	Tooltip.attach(leave.Instance, "Back to the Lounge")

	local root: Frame = Create("Frame", {
		Name = "RoomHeader",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		AnchorPoint = Vector2.new(0.5, 0),
		-- Centred on the screen, level with the top bar.
		Position = UDim2.new(0.5, 0, 0, Theme.Space.XS),
		Size = UDim2.fromOffset(0, 56),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(Theme.Color.Line),
			Style.padding(0, 8, 0, 8),
			Style.list(
				Enum.FillDirection.Horizontal,
				12,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			hostAvatar.Instance,
			info,
			divider,
			toTable.Instance,
			toAudience.Instance,
			leave.Instance,
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(root)

	local shownHostId = 0
	local function paintHost(userId: number)
		if userId == shownHostId and shownHostId ~= 0 then
			hostAvatar:setVoiceLevel(VoiceController.level(userId))
			hostAvatar:setMuted(VoiceController.isMuted(userId))
		end
	end
	VoiceController.LevelChanged:Connect(function(userId, level)
		if userId == shownHostId and shownHostId ~= 0 then
			hostAvatar:setVoiceLevel(level)
		end
	end)
	VoiceController.MuteChanged:Connect(paintHost)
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
		title.Text = if name ~= "" then name else options.fallbackName

		local parts = {}
		local hostId = attr(folder, "HostUserId", 0)
		hostAvatar.Instance.Visible = hostId ~= 0
		if hostId ~= 0 then
			if hostId ~= shownHostId then
				shownHostId = hostId
				local old = hostAvatar.Instance:FindFirstChild("ProfileHit")
				if old then
					old:Destroy()
				end
				ProfileCard.attach(hostAvatar.Instance, hostId)
			end
			hostAvatar:setUserId(hostId)
			paintHost(hostId)
			local host = Players:GetPlayerByUserId(hostId)
			local hostName = if host then host.DisplayName else "away"
			table.insert(
				parts,
				`Hosted by <font color="#D4AF37">{(string.gsub(hostName, "[<>&]", ""))}</font>`
			)
		end
		local code = attr(folder, "JoinCode", "")
		if code ~= "" then
			local lock = if attr(folder, "Private", false) then "Private · " else ""
			table.insert(parts, `{lock}Code <b>{code}</b>`)
		end
		table.insert(parts, `{count(options.tableSeats)}/{#options.tableSeats} seated`)
		table.insert(parts, `{count(options.audienceSpots)}/{#options.audienceSpots} watching`)
		meta.Text = table.concat(parts, "  ·  ")

		local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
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
