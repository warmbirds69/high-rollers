--!nonstrict
-- Discord-style row of the people at the table, at the bottom centre (the references'
-- seat bar): name tag, round headshot with the host's crown and gold ring, your own ring
-- in purple, and the seat number. Only occupied seats are shown; it follows the seats'
-- HR_OccupantUserId attributes. Speaking rings arrive with the synced camera (M7).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local ProfileCard = require(script.Parent.ProfileCard)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

export type Options = {
	folder: Instance, -- ReplicatedStorage.HR_Room
	tableSeats: { BasePart },
	hostSeat: number,
}

local AVATAR_SIZE = 72
-- Centred in the space left of the chat column.
local CENTER_OFFSET = -196

local SeatRow = {}

local function nameTag(text: string, isHost: boolean): Frame
	return Create("Frame", {
		Name = "Tag",
		BackgroundColor3 = if isHost then Theme.Color.Gold else Theme.Color.Panel,
		BackgroundTransparency = if isHost then 0 else 0.1,
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Children = {
			Style.corner(8),
			Style.padding(0, 8),
			Create("UISizeConstraint", { MaxSize = Vector2.new(AVATAR_SIZE + 28, 24) }),
			Style.text("Label", text, {
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				TextColor3 = if isHost then Theme.Color.TextOnGold else Theme.Color.Text,
				TextTruncate = Enum.TextTruncate.AtEnd,
			}),
		},
	})
end

function SeatRow.new(options: Options)
	local localPlayer = Players.LocalPlayer

	local root: Frame = Create("Frame", {
		Name = "SeatRow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, CENTER_OFFSET, 1, -Theme.Space.M),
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
	Layers.applyScale(root)

	-- Live voice state on the avatars: green ring while talking, mic-off badge when muted.
	local shown: { [number]: { avatar: any, ring: string } } = {}
	local function paint(userId: number)
		local item = shown[userId]
		if item then
			item.avatar:setRing(if VoiceController.isSpeaking(userId) then "voice" else item.ring)
			item.avatar:setMuted(VoiceController.isMuted(userId) or VoiceController.isLocallyMuted(userId))
		end
	end
	VoiceController.SpeakingChanged:Connect(paint)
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
				local isMe = userId == localPlayer.UserId
				local avatar = Avatar.new({
					userId = userId,
					size = AVATAR_SIZE,
					ring = if isHost then "gold" elseif isMe then "purple" else "none",
					role = if isHost then "Host" else nil,
					layoutOrder = 2,
				})
				ProfileCard.attach(avatar.Instance, userId)
				shown[userId] =
					{ avatar = avatar, ring = if isHost then "gold" elseif isMe then "purple" else "none" }
				paint(userId)
				Create("Frame", {
					Name = `Seat_{index}`,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(AVATAR_SIZE + 28, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					LayoutOrder = index,
					Children = {
						Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center),
						nameTag(if player then player.DisplayName else "…", isHost),
						avatar.Instance,
						Style.text(
							"Meta",
							if index == options.hostSeat then "Host seat" else `Seat {index}`,
							{
								LayoutOrder = 3,
								TextColor3 = Theme.Color.Text,
								TextStrokeTransparency = 0.6,
							}
						),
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
	Players.PlayerAdded:Connect(schedule)
	rebuild()

	return { Instance = root }
end

return SeatRow
