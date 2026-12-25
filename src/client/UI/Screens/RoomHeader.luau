--!nonstrict
-- Room header at the top centre (the references' room title block):
--   [host avatar] crown Room name                              | [seat buttons] [Leave]
--                 Hosted by X · Code K7M2QA · 4/9 seated · 2/16 watching
-- Everything shown is live. Moving is a request; the server decides and the header
-- updates only when the server has moved you. The host and mods get Quick seat / Unseat and
-- Change seat; everyone else gets Raise hand while they're in the audience.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Button = require(script.Parent.Parent.Components.Button)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Tooltip = require(script.Parent.Parent.Components.Tooltip)
local Toast = require(script.Parent.Parent.Components.Toast)
local ProfileCard = require(script.Parent.ProfileCard)
local SeatPicker = require(script.Parent.SeatPicker)
local ShopPanel = require(script.Parent.ShopPanel)
local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local RaisedHands = require(ReplicatedStorage.Shared.Room.RaisedHands)
local RoomContext = require(script.Parent.Parent.Parent.Controllers.RoomContext)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

export type Options = {
	folder: Instance, -- ReplicatedStorage.HR_Room
	tableSeats: { BasePart },
	audienceSpots: { BasePart },
	hostSeat: number,
}

local REFUSED_TEXT = {
	Taken = "Someone just took that seat.",
	HostOnly = "That seat is the host's.",
	Full = "No free seats right now.",
	Invalid = "That seat isn't available.",
	InMatch = "You're in a game. Press Leave game first.",
	StaffOnly = "Raise your hand and the host or a mod will seat you.",
}

local TOP_BUTTON_H = 40 -- the buttons in the top row (TopBar)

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
	Chunky.ink(title)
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
			Style.art("crown", 24, { LayoutOrder = 1 }),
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

	local unseat = Button.new({ text = "Unseat", variant = "danger", art = "players", layoutOrder = 5 })
	Tooltip.attach(unseat.Instance, "Move to the audience")
	local quickSeat = Button.new({ text = "Quick seat", variant = "primary", art = "seat", layoutOrder = 5 })
	Tooltip.attach(quickSeat.Instance, "Sit in any open seat at the table")
	local raiseHand = Button.new({ text = "Raise hand", variant = "primary", art = "hand", layoutOrder = 5 })
	Tooltip.attach(raiseHand.Instance, "Ask the host for a seat at the table")
	local lowerHand =
		Button.new({ text = "Lower hand", variant = "secondary", art = "hand", layoutOrder = 5 })
	Tooltip.attach(lowerHand.Instance, "Your hand is up. Lower it to leave the line")
	local changeSeat =
		Button.new({ text = "Change seat", variant = "secondary", art = "grid", layoutOrder = 6 })
	Tooltip.attach(changeSeat.Instance, "Pick a table seat or watch from the audience")
	local leave = Button.new({ text = "Leave", variant = "danger", art = "leave", layoutOrder = 7 })
	Tooltip.attach(leave.Instance, "Back to the menu")

	-- Your Table Chips: a gold chip and the balance. Opens the chip shop.
	local chipText = Style.text("Button", "0", { LayoutOrder = 2, TextColor3 = Theme.Color.GoldSoft })
	Chunky.ink(chipText)
	local chipPill: TextButton = Create("TextButton", {
		Name = "Chips",
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Theme.Color.ButtonDark,
		Size = UDim2.fromOffset(0, Theme.Size.ControlHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 4,
		Children = {
			Style.corner(Theme.Radius.Control),
			Chunky.outline(),
			Chunky.rim(Theme.Color.Gold),
			Chunky.bevel(),
			Style.padding(0, 12, 0, 6),
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.art("chip", 30, { LayoutOrder = 1 }),
			chipText,
		},
	})
	Tooltip.attach(chipPill, "Your chips. Open the shop")
	chipPill.Activated:Connect(function()
		ShopPanel.open("chips")
	end)
	local function showChips()
		local value = player:GetAttribute("HR_Chips")
		chipText.Text = ChipRules.format(if type(value) == "number" then value else 0)
	end
	player:GetAttributeChangedSignal("HR_Chips"):Connect(showChips)
	showChips()

	local root: Frame = Create("Frame", {
		Name = "RoomHeader",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		AnchorPoint = Vector2.new(0.5, 0),
		-- Centred on the screen; place() below picks the height.
		Position = UDim2.new(0.5, 0, 0, Theme.Space.XS),
		Size = UDim2.fromOffset(0, 56),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Chunky.outline(),
			Chunky.rim(Theme.Color.Gold),
			Chunky.grade(),
			Style.padding(0, 10, 0, 10),
			Style.list(
				Enum.FillDirection.Horizontal,
				12,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			hostAvatar.Instance,
			info,
			divider,
			chipPill,
			unseat.Instance,
			quickSeat.Instance,
			raiseHand.Instance,
			lowerHand.Instance,
			changeSeat.Instance,
			leave.Instance,
		},
		Parent = Layers.get().Main,
	})
	-- Keeps clear of the left rail, which starts at the same height.
	Layers.applyScale(root, nil, function(screen)
		return Vector2.new(screen.X - 2 * 68, math.huge)
	end)

	-- On a PC it sits in the top row, level with Servers and Settings, as long as it fits
	-- between them and stays centred. Otherwise, and on phones, it goes just under that row.
	local main = Layers.get().Main
	local row = Layers.topBarArea()
	local function place()
		if not root.Visible then
			return
		end
		local free = ScreenState.TopRowFree:get()
		local centre = main.AbsolutePosition.X + main.AbsoluteSize.X / 2
		local room = 2 * math.min(centre - free.X, free.Y - centre) - 2 * Theme.Space.M
		local raised = not Viewport.isPhone() and row.AbsoluteSize.Y > 0 and root.AbsoluteSize.X <= room
		local y = Theme.Space.XS
		if raised then
			local middle = row.AbsolutePosition.Y + row.AbsoluteSize.Y / 2 - main.AbsolutePosition.Y
			y = math.floor(middle - TOP_BUTTON_H / 2 + 0.5) -- its top edge level with the buttons'
		end
		root.Position = UDim2.new(0.5, 0, 0, y)
		ScreenState.HeaderRaised:set(raised)
	end
	for _, object in { root, main, row } :: { any } do
		object:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	end
	root:GetPropertyChangedSignal("Visible"):Connect(place)
	row:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
	ScreenState.TopRowFree.Changed:Connect(place)
	Viewport.Breakpoint.Changed:Connect(place)
	place()

	-- Phones: Quick seat and Unseat keep their words, the other buttons show their icon only,
	-- and the details keep to the essentials.
	local function layOut()
		local phone = Viewport.isPhone()
		for _, button in { changeSeat, leave } do
			button:setIconOnly(phone)
		end
		divider.Visible = not phone
	end
	Viewport.Breakpoint.Changed:Connect(layOut)
	layOut()

	local shownHostId = 0
	local function paintHost(userId: number)
		if userId == shownHostId and shownHostId ~= 0 then
			hostAvatar:setVoiceLevel(VoiceController.level(userId))
			hostAvatar:setMuted(VoiceController.isMuted(userId), VoiceController.isMutedByStaff(userId))
		end
	end
	VoiceController.LevelChanged:Connect(function(userId, level)
		if userId == shownHostId and shownHostId ~= 0 then
			hostAvatar:setVoiceLevel(level)
		end
	end)
	VoiceController.MuteChanged:Connect(paintHost)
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

	-- Shown when the room has no name (Studio).
	local function mapName(): string
		local env = Environments.byId[attr(folder, "EnvironmentId", Environments.default)]
		return if env then env.displayName else ""
	end

	local function refresh()
		local name = attr(folder, "RoomName", "")
		title.Text = if name ~= "" then name else mapName()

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
			if not Viewport.isPhone() then
				table.insert(
					parts,
					`Hosted by <font color="#D4AF37">{(string.gsub(hostName, "[<>&]", ""))}</font>`
				)
			end
		end
		local code = attr(folder, "JoinCode", "")
		if code ~= "" then
			local lock = if attr(folder, "Private", false) then "Private · " else ""
			table.insert(parts, `{lock}Code <b>{code}</b>`)
		end
		table.insert(parts, `{count(options.tableSeats)}/{#options.tableSeats} seated`)
		if not Viewport.isPhone() then
			table.insert(parts, `{count(options.audienceSpots)}/{#options.audienceSpots} watching`)
		end
		meta.Text = table.concat(parts, "  ·  ")

		local spot = player:GetAttribute("HR_Spot")
		local atTable = type(spot) == "string" and string.sub(spot, 1, 6) == "table:"
		-- In a table game you stay in your seat until it ends or you leave the game.
		local inMatch = player:GetAttribute("HR_InMatch") == true
		local staff = RoomContext.isStaff(player)
		local handUp = player:GetAttribute(RaisedHands.ATTRIBUTE) ~= nil
		unseat.Instance.Visible = staff and atTable and not inMatch
		quickSeat.Instance.Visible = staff and not atTable and not inMatch
		changeSeat.Instance.Visible = staff and not inMatch
		raiseHand.Instance.Visible = not staff and not atTable and not handUp
		lowerHand.Instance.Visible = not staff and not atTable and handUp
		leave.Instance.Visible = not inMatch
		-- Players in a match get the slim match strip here instead (BluffHud).
		root.Visible = not inMatch and not ScreenState.HideRoomHeader:get()
	end

	unseat.Activated:Connect(function()
		NetClient.fire("Seat_Request", { kind = "audience" })
	end)
	quickSeat.Activated:Connect(function()
		NetClient.fire("Seat_Request", { kind = "table", quick = true })
	end)
	raiseHand.Activated:Connect(function()
		NetClient.fire("Hand_Raise", true)
	end)
	lowerHand.Activated:Connect(function()
		NetClient.fire("Hand_Raise", false)
	end)
	changeSeat.Activated:Connect(function()
		SeatPicker.backTo = nil
		SeatPicker.open(player.UserId)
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

	for _, name in { "HR_Spot", "HR_Mod", RaisedHands.ATTRIBUTE } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	NetClient.on("Seat_Refused", function(reason: string)
		Toast.show(REFUSED_TEXT[reason] or "You can't move there right now.", "error", 3)
	end)
	for _, list in { options.tableSeats, options.audienceSpots } do
		for _, seat in list do
			seat:GetAttributeChangedSignal("HR_OccupantUserId"):Connect(refresh)
		end
	end
	player:GetAttributeChangedSignal("HR_InMatch"):Connect(refresh)
	ScreenState.HideRoomHeader.Changed:Connect(refresh)
	Viewport.Breakpoint.Changed:Connect(refresh)
	for _, name in { "RoomName", "JoinCode", "Private", "HostUserId", "EnvironmentId" } do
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
