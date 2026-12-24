--!nonstrict
-- Discord-style row of the people at the table, at the bottom centre (the references'
-- seat bar): title tag on top (the player's equipped title, blank when none), round
-- headshot with the host's crown, voice halo and karma (if any), and the name underneath. Only occupied
-- seats are shown; it follows the seats' HR_OccupantUserId attributes and titles.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local KarmaPill = require(script.Parent.Parent.Components.KarmaPill)
local CosmeticStyle = require(script.Parent.Parent.Core.CosmeticStyle)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local ProfileCard = require(script.Parent.ProfileCard)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

export type Options = {
	folder: Instance, -- ReplicatedStorage.HR_Room
	tableSeats: { BasePart },
	hostSeat: number,
}

local AVATAR_SIZE = 72
local SIDE = 72 -- kept free on both sides, for the left rail

local SeatRow = {}

-- The equipped title in a small pill above the picture. With no title the space stays
-- empty (same height), so the pictures line up.
local function titleTag(userId: number): Frame
	local item = CosmeticStyle.item(userId, "title")
	local hasTitle = item.id ~= Cosmetics.DEFAULT.title
	local text = Style.text("Label", item.name, {
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	if hasTitle then
		CosmeticStyle.paint(text, item)
	end
	return Create("Frame", {
		Name = "Tag",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = if hasTitle then 0.1 else 1,
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Children = {
			Style.corner(8),
			Style.padding(0, 8),
			Create("UISizeConstraint", { MaxSize = Vector2.new(AVATAR_SIZE + 28, 24) }),
			if hasTitle then Chunky.outline(2) else nil,
			if hasTitle then text else nil,
		},
	})
end

function SeatRow.new(options: Options)
	local root: Frame = Create("Frame", {
		Name = "SeatRow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Bottom
			),
		},
		Parent = Layers.get().Main,
	})
	-- Always in the true centre of the screen, however many are seated. A long row shrinks
	-- before it reaches the chat column, or the left rail when the chat is closed.
	local _, refit = Layers.applyScale(root, nil, function(screen)
		local side = math.max(SIDE, ScreenState.ChatWidth:get() + Theme.Space.S)
		return Vector2.new(screen.X - side * 2, math.huge)
	end)
	local function place()
		root.Position = UDim2.new(0.5, 0, 1, if Viewport.isPhone() then -2 else -Theme.Space.M)
	end
	Viewport.Breakpoint.Changed:Connect(place)
	place()
	ScreenState.ChatWidth.Changed:Connect(refit)

	-- Live voice state on the avatars: green ring while talking, mic-off badge when muted.
	local shown: { [number]: any } = {}
	local function paint(userId: number)
		local avatar = shown[userId]
		if avatar then
			avatar:setVoiceLevel(VoiceController.level(userId))
			avatar:setMuted(VoiceController.isMuted(userId) or VoiceController.isLocallyMuted(userId))
		end
	end
	VoiceController.LevelChanged:Connect(function(userId, level)
		local avatar = shown[userId]
		if avatar then
			avatar:setVoiceLevel(level)
		end
	end)
	VoiceController.MuteChanged:Connect(paint)

	local function rebuild()
		table.clear(shown)
		for _, child in root:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local hostId = options.folder:GetAttribute("HostUserId")
		for index, seat in options.tableSeats do
			local userId = seat:GetAttribute("HR_OccupantUserId")
			if type(userId) == "number" and userId ~= 0 then
				local player = Players:GetPlayerByUserId(userId)
				local isHost = userId == hostId
				local avatar = Avatar.new({
					userId = userId,
					size = AVATAR_SIZE,
					role = if isHost then "Host" else nil,
					layoutOrder = 2,
				})
				local karma = KarmaPill.new({ userId = userId, hideZero = true })
				karma.AnchorPoint = Vector2.new(0.5, 1)
				karma.Position = UDim2.new(0.5, 0, 1, 5)
				karma.ZIndex = 2
				karma.Parent = avatar.Instance
				ProfileCard.attach(avatar.Instance, userId)
				shown[userId] = avatar
				paint(userId)
				Create("Frame", {
					Name = `Seat_{index}`,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(AVATAR_SIZE + 28, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = index,
					Children = {
						Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center),
						titleTag(userId),
						avatar.Instance,
						Style.text("Button", if player then player.DisplayName else "…", {
							LayoutOrder = 3,
							Children = { Chunky.ink(nil) },
							AutomaticSize = Enum.AutomaticSize.Y,
							Size = UDim2.fromOffset(AVATAR_SIZE + 28, 0),
							TextXAlignment = Enum.TextXAlignment.Center,
							TextTruncate = Enum.TextTruncate.AtEnd,
							TextColor3 = if isHost then Theme.Color.Gold else Theme.Color.Text,
						}),
					},
					Parent = root,
				})
			end
		end
	end

	local scheduled = false
	local function schedule()
		if scheduled then
			return
		end
		scheduled = true
		task.defer(function()
			scheduled = false
			rebuild()
		end)
	end
	for _, seat in options.tableSeats do
		seat:GetAttributeChangedSignal("HR_OccupantUserId"):Connect(schedule)
	end
	options.folder:GetAttributeChangedSignal("HostUserId"):Connect(schedule)
	-- Titles change live when someone equips one.
	local function watchTitle(player: Player)
		player:GetAttributeChangedSignal(Cosmetics.ATTRIBUTE.title):Connect(schedule)
	end
	for _, player in Players:GetPlayers() do
		watchTitle(player)
	end
	Players.PlayerAdded:Connect(function(player)
		watchTitle(player)
		schedule()
	end)
	rebuild()

	return { Instance = root }
end

return SeatRow
