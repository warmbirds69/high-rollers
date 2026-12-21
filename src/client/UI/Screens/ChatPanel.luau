--!nonstrict
-- Chat column on the right of the screen (the references' chat), built on Roblox's
-- TextChatService: messages are sent with TextChannel:SendAsync and shown from
-- TextChatService.MessageReceived, so Roblox's filtering, privacy settings and chat
-- restrictions all still apply. Bubble chat over avatars is unchanged.
--
-- Messages from the same person within GROUP_SECONDS are grouped under one header,
-- like Discord. Joins and leaves appear as quiet system lines.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local IconButton = require(script.Parent.Parent.Components.IconButton)

local ChatPanel = {}

local WIDTH = 380
local TOP_OFFSET = 8
local MAX_ROWS = 120
local GROUP_SECONDS = 120
local MAX_LENGTH = 200

local STATUS_TEXT = {
	[Enum.TextChatMessageStatus.Floodchecked] = "You're sending messages too fast.",
	[Enum.TextChatMessageStatus.TextFilterFailed] = "That message couldn't be sent.",
	[Enum.TextChatMessageStatus.InvalidPrivacySettings] = "Your Roblox settings don't allow chat.",
	[Enum.TextChatMessageStatus.InvalidTextChannelPermissions] = "You can't chat here right now.",
	[Enum.TextChatMessageStatus.MessageTooLong] = "That message is too long.",
}

export type ChatPanel = {
	Instance: Frame,
	VisibilityChanged: Signal.Signal<boolean>,
	setVisible: (self: ChatPanel, visible: boolean) -> (),
	isVisible: (self: ChatPanel) -> boolean,
}

local function hostUserId(): number
	local room = ReplicatedStorage:FindFirstChild("HR_Room")
	local id = room and room:GetAttribute("HostUserId")
	return if type(id) == "number" then id else 0
end

local function clock(): string
	return (string.gsub(os.date("%I:%M %p"), "^0", ""))
end

function ChatPanel.new(): ChatPanel
	local localPlayer = Players.LocalPlayer
	local visibilityChanged = Signal.new() :: Signal.Signal<boolean>

	local list: ScrollingFrame = Create("ScrollingFrame", {
		Name = "Messages",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -64),
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = Theme.Color.Line,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.ScrollBar,
		Children = {
			Style.padding(Theme.Space.S, Theme.Space.S, Theme.Space.S, Theme.Space.S),
			Create("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 6),
			}),
		},
	})

	local ring = Style.stroke(Theme.Color.Line)
	local input: TextBox = Create("TextBox", {
		Name = "Input",
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = Theme.Font.Body,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		PlaceholderText = 'Type a message ("/" to chat)',
		PlaceholderColor3 = Theme.Color.TextMuted,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -62, 1, 0),
	})
	local send =
		IconButton.new({ icon = "chevron-right", accessibleName = "Send", variant = "ghost", size = 36 })
	send.Instance.AnchorPoint = Vector2.new(1, 0.5)
	send.Instance.Position = UDim2.new(1, -6, 0.5, 0)

	local inputBar: Frame = Create("Frame", {
		Name = "InputBar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, 48),
		BackgroundColor3 = Theme.Color.Card,
		Children = {
			Style.corner(Theme.Radius.Pill),
			ring,
			input,
			send.Instance,
		},
	})

	local root: Frame = Create("Frame", {
		Name = "Chat",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -Theme.Space.M, 0, TOP_OFFSET),
		Size = UDim2.new(0, WIDTH, 1, -TOP_OFFSET - Theme.Space.M),
		BackgroundColor3 = Theme.Color.Base,
		BackgroundTransparency = 0.45,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.padding(Theme.Space.S, Theme.Space.S, Theme.Space.S, Theme.Space.S),
			list,
			inputBar,
		},
		Parent = Layers.get().Main,
	})
	-- Scales from the top-right corner, so it stays docked on every screen size.
	Layers.applyScale(root)

	---------------------------------------------------------------- rows
	local order = 0
	local rows: { Frame } = {}
	local last: { userId: number, at: number, body: Frame }? = nil

	local function nearBottom(): boolean
		local maxY = list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y
		return list.CanvasPosition.Y >= maxY - 40
	end

	local function push(row: Frame)
		local stick = nearBottom()
		order += 1
		row.LayoutOrder = order
		row.Parent = list
		table.insert(rows, row)
		while #rows > MAX_ROWS do
			local oldest = table.remove(rows, 1)
			if oldest then
				oldest:Destroy()
			end
		end
		if stick then
			task.defer(function()
				list.CanvasPosition = Vector2.new(0, math.max(0, list.AbsoluteCanvasSize.Y))
			end)
		end
	end

	local function messageText(text: string): TextLabel
		return Style.text("Body", text, {
			Name = "Text",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
			RichText = false,
		})
	end

	local function systemLine(text: string, color: Color3?)
		last = nil
		push(Create("Frame", {
			Name = "System",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				Style.padding(2, 4, 2, 4),
				Style.text("Meta", text, {
					Size = UDim2.fromScale(1, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					TextWrapped = true,
					TextColor3 = color or Theme.Color.TextMuted,
				}),
			},
		}))
	end

	local function userLine(userId: number, name: string, text: string)
		local now = os.clock()
		if last and last.userId == userId and now - last.at < GROUP_SECONDS then
			last.at = now
			local stick = nearBottom()
			messageText(text).Parent = last.body
			if stick then
				task.defer(function()
					list.CanvasPosition = Vector2.new(0, math.max(0, list.AbsoluteCanvasSize.Y))
				end)
			end
			return
		end

		local isHost = userId ~= 0 and userId == hostUserId()
		local isMe = userId == localPlayer.UserId
		local nameColor = if isHost
			then Theme.Color.Gold
			elseif isMe then Theme.Color.PurpleSoft
			else Theme.Color.Text

		local header: Frame = Create("Frame", {
			Name = "Header",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 20),
			LayoutOrder = 0,
			Children = {
				Style.list(
					Enum.FillDirection.Horizontal,
					6,
					Enum.HorizontalAlignment.Left,
					Enum.VerticalAlignment.Center
				),
				if isHost then Style.icon("crown", 16, Theme.Color.Gold, { LayoutOrder = 0 }) else nil,
				Style.text("BodyStrong", name, { LayoutOrder = 1, TextColor3 = nameColor }),
				Style.text("Meta", clock(), { LayoutOrder = 2 }),
			},
		})
		local body: Frame = Create("Frame", {
			Name = "Body",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(48, 0),
			Size = UDim2.new(1, -48, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
				header,
				messageText(text),
			},
		})
		local avatar = Avatar.new({ userId = userId, size = 38, ring = if isHost then "gold" else "none" })
		local row: Frame = Create("Frame", {
			Name = "Message",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = { avatar.Instance, body },
		})
		push(row)
		last = { userId = userId, at = now, body = body }
	end

	---------------------------------------------------------------- TextChatService
	TextChatService.MessageReceived:Connect(function(message: TextChatMessage)
		if message.Status ~= Enum.TextChatMessageStatus.Success then
			return
		end
		local source = message.TextSource
		if source then
			local player = Players:GetPlayerByUserId(source.UserId)
			local name = if player then player.DisplayName else source.Name
			userLine(source.UserId, name, message.Text)
		else
			systemLine(message.Text)
		end
	end)

	local function generalChannel(): TextChannel?
		local channels = TextChatService:FindFirstChild("TextChannels")
		local channel = channels and channels:FindFirstChild("RBXGeneral")
		return if channel and channel:IsA("TextChannel") then channel else nil
	end

	local sending = false
	local function submit()
		local text = string.gsub(input.Text, "^%s+", "")
		text = string.gsub(text, "%s+$", "")
		if text == "" or sending then
			return
		end
		local channel = generalChannel()
		if not channel then
			systemLine("Chat isn't ready yet. Try again in a moment.", Theme.Color.DangerSoft)
			return
		end
		input.Text = ""
		sending = true
		task.spawn(function()
			local ok, result = pcall(function()
				return channel:SendAsync(text)
			end)
			sending = false
			if not ok then
				systemLine("That message couldn't be sent.", Theme.Color.DangerSoft)
			elseif result and STATUS_TEXT[result.Status] then
				systemLine(STATUS_TEXT[result.Status], Theme.Color.DangerSoft)
			end
		end)
	end

	input:GetPropertyChangedSignal("Text"):Connect(function()
		local length = utf8.len(input.Text)
		if length and length > MAX_LENGTH then
			input.Text = string.sub(input.Text, 1, (utf8.offset(input.Text, MAX_LENGTH + 1) :: number) - 1)
		end
	end)
	input.FocusLost:Connect(function(enterPressed)
		ring.Color = Theme.Color.Line
		ring.Thickness = Theme.Size.StrokeWidth
		if enterPressed then
			submit()
		end
	end)
	input.Focused:Connect(function()
		ring.Color = Theme.Color.Gold
		ring.Thickness = Theme.Size.FocusStrokeWidth
	end)
	send.Activated:Connect(submit)

	UserInputService.InputBegan:Connect(function(key, processed)
		if not processed and key.KeyCode == Enum.KeyCode.Slash and root.Visible then
			task.defer(function()
				input:CaptureFocus()
				input.Text = string.gsub(input.Text, "/$", "")
			end)
		end
	end)

	---------------------------------------------------------------- joins and leaves
	Players.PlayerAdded:Connect(function(player)
		systemLine(`{player.DisplayName} joined`)
	end)
	Players.PlayerRemoving:Connect(function(player)
		systemLine(`{player.DisplayName} left`)
	end)
	systemLine("Welcome to HIGH ROLLERS. Be kind; chat is filtered by Roblox.")

	local self = { Instance = root, VisibilityChanged = visibilityChanged } :: ChatPanel

	function self:setVisible(visible: boolean)
		if root.Visible ~= visible then
			root.Visible = visible
			visibilityChanged:Fire(visible)
		end
	end

	function self:isVisible(): boolean
		return root.Visible
	end

	return self
end

return ChatPanel
