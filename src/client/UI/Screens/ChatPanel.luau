--!nonstrict
-- Chat column on the right of the screen (the references' chat), built on Roblox's
-- TextChatService: messages are sent with TextChannel:SendAsync and shown from
-- TextChatService.MessageReceived, so Roblox's filtering, privacy settings and chat
-- restrictions all still apply. Bubble chat is turned off in UIController.
--
-- Look: no panel box. Messages sit straight over the room with a soft text shadow and
-- get a dark backing only when hovered, like the reference.
--
-- Replies: click a message or picture, or swipe it to the left on touch (a tap shows its
-- buttons). The answer can be words or a picture. It carries only the key of what it answers
-- (ReplyRules) and every client draws the quoted strip from what it already received, so
-- quotes only ever show what Roblox let this player see. An unknown key shows no quote.
--
-- A reply to one of your own messages is drawn in gold, on your screen only.
--
-- A new comment on someone's profile shows as an all-white message with a gold outline, a
-- shine sweeping over it now and then, and a soft jingle.
-- Clicking it opens that profile.
--
-- Pictures: the button in the input bar opens PicturePanel (for players with the Pictures
-- pass; it opens the shop for others). The server sends each picture to who may see it.
--
-- Every row uses fixed pixel widths with AutomaticSize Y, so wrapped text always grows
-- its row instead of being cut off.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Motion = require(script.Parent.Parent.Core.Motion)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local IconButton = require(script.Parent.Parent.Components.IconButton)
local Picture = require(script.Parent.Parent.Components.Picture)
local PictureIcon = require(script.Parent.Parent.Components.PictureIcon)
local PicturePicker = require(script.Parent.Parent.Components.PicturePicker)
local Toast = require(script.Parent.Parent.Components.Toast)
local ProfileCard = require(script.Parent.ProfileCard)
local ProfilePanel = require(script.Parent.ProfilePanel)
local PicturePanel = require(script.Parent.PicturePanel)
local BoardRules = require(ReplicatedStorage.Shared.Social.BoardRules)
local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local ReplyRules = require(ReplicatedStorage.Shared.Social.ReplyRules)
local Sfx = require(script.Parent.Parent.Parent.Controllers.Sfx)

local ChatPanel = {}

local WIDTH = 380
local PHONE_WIDTH = 280
local TOP_OFFSET = 8
local PHONE_TOP_OFFSET = 50 -- starts under the room bar, so its buttons stay usable
local BOTTOM_OFFSET = 8
local SCROLLBAR = 4
local ROW_PAD_X = 8
local AVATAR = 32
local GUTTER = AVATAR + 10 -- avatar column, text starts here
local EDGE = 3 -- keeps the gold border of a reply inside the scrolling frame, which clips
local INPUT_H = 46
local BANNER_H = 30
local MAX_ROWS = 120
local GROUP_SECONDS = 120
local MAX_LENGTH = 200
local PILL_H = 28 -- the Reply and Remove buttons
local PHONE_PILL_H = 38 -- phones shrink the whole column
local SWIPE_BACK = TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local PICTURE = 200 -- posted pictures are squares this big, or less in a narrower column

local SHADOW = Color3.new(0, 0, 0)
local SHADOW_T = 0.55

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
	Received: Signal.Signal<>, -- a message from someone else
	setVisible: (self: ChatPanel, visible: boolean) -> (),
	isVisible: (self: ChatPanel) -> boolean,
	isTyping: (self: ChatPanel) -> boolean,
}

type Record = { userId: number, name: string, text: string, color: Color3, image: number? }

local function hostUserId(): number
	local room = ReplicatedStorage:FindFirstChild("HR_Room")
	local id = room and room:GetAttribute("HostUserId")
	return if type(id) == "number" then id else 0
end

local function clock(): string
	return (string.gsub(os.date("%I:%M %p"), "^0", ""))
end

-- Roblox system messages arrive as rich text; show them as plain text.
local ENTITIES = { lt = "<", gt = ">", amp = "&", quot = '"', apos = "'" }
local function plain(text: string): string
	local stripped = string.gsub(text, "<[^>]*>", "")
	stripped = string.gsub(stripped, "&(%a+);", function(name)
		return ENTITIES[name]
	end)
	return stripped
end

local function shadowed(label: TextLabel): TextLabel
	label.TextStrokeColor3 = SHADOW
	label.TextStrokeTransparency = SHADOW_T
	return label
end

-- The comment messages' shine: a band of light that crosses the white and its gold edge.
local SHINE = TweenInfo.new(1.3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 2.2)
local function band(rest: Color3, light: Color3): ColorSequence
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, rest),
		ColorSequenceKeypoint.new(0.36, rest),
		ColorSequenceKeypoint.new(0.5, light),
		ColorSequenceKeypoint.new(0.64, rest),
		ColorSequenceKeypoint.new(1, rest),
	})
end
local PAPER = band(Color3.new(1, 1, 1), Color3.fromRGB(255, 224, 138))
local EDGE_GOLD = band(Theme.Color.Gold, Color3.fromRGB(255, 250, 225))

local function shiny(row: GuiObject)
	local paper = Create("UIGradient", { Name = "Shine", Color = PAPER, Rotation = 20, Parent = row })
	local edge = Create("UIGradient", { Name = "Shine", Color = EDGE_GOLD, Rotation = 20 })
	Create("UIStroke", {
		Name = "GoldEdge",
		Color = Color3.new(1, 1, 1), -- the gradient colours it
		Thickness = EDGE,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = Enum.BorderStrokePosition.Outer,
		Children = { edge },
		Parent = row,
	})
	for _, gradient in { paper, edge } do
		gradient.Offset = Vector2.new(-1, 0)
		if Motion.isReduced() then
			continue
		end
		local tween = TweenService:Create(gradient, SHINE, { Offset = Vector2.new(1, 0) })
		tween:Play()
		row.Destroying:Connect(function()
			tween:Cancel()
		end)
	end
end

function ChatPanel.new(): ChatPanel
	local localPlayer = Players.LocalPlayer
	local visibilityChanged = Signal.new() :: Signal.Signal<boolean>
	local received = Signal.new() :: Signal.Signal<>
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.MouseEnabled
	local width = if Viewport.isPhone() then PHONE_WIDTH else WIDTH
	local pillHeight = if Viewport.isPhone() then PHONE_PILL_H else PILL_H
	local bareLine = if Viewport.isPhone() then 5 else 1 -- padding; enough height to swipe
	local ROW_W = width - SCROLLBAR - EDGE * 2
	local TEXT_W = ROW_W - ROW_PAD_X * 2 - GUTTER

	-- The rows stack from the top of a column that sits at the bottom of the list while there
	-- are few of them. (A bottom-aligned list straight inside a scrolling frame looks the
	-- same, but once it is taller than the frame its oldest rows can't be scrolled to.)
	local column: Frame = Create("Frame", {
		Name = "Column",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Children = {
			Create("UIListLayout", {
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6), -- room for the borders of two outlined messages in a row
			}),
			Style.padding(EDGE),
		},
	})
	local list: ScrollingFrame = Create("ScrollingFrame", {
		Name = "Messages",
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 1, -(INPUT_H + 8)),
		CanvasSize = UDim2.fromOffset(0, 0),
		ScrollBarThickness = SCROLLBAR,
		ScrollBarImageColor3 = Theme.Color.Line,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		VerticalScrollBarInset = Enum.ScrollBarInset.Always,
		Children = { column },
	})

	---------------------------------------------------------------- input + reply banner
	local ring = Chunky.rim(Theme.Color.Gold)
	local input: TextBox = Create("TextBox", {
		Name = "Input",
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = Theme.Font.Body,
		TextSize = Theme.TextSize.Body,
		TextColor3 = Theme.Color.Text,
		PlaceholderText = 'Type... ("/" to chat)',
		PlaceholderColor3 = Theme.Color.TextMuted,
		Text = "",
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Position = UDim2.fromOffset(16, 0),
		Size = UDim2.new(1, -62, 1, 0),
	})
	local send =
		IconButton.new({ icon = "chevron-right", accessibleName = "Send", variant = "active", size = 36 })
	send.Instance.AnchorPoint = Vector2.new(1, 0.5)
	send.Instance.Position = UDim2.new(1, -6, 0.5, 0)
	local arrow = send.Instance:FindFirstChild("Icon")
	if arrow and arrow:IsA("ImageLabel") then
		arrow.Size = UDim2.fromOffset(34, 34) -- the chevron fills only the middle of its cell
	end

	local addPicture =
		IconButton.new({ icon = "plus", accessibleName = "SendPicture", variant = "ghost", size = 36 })
	addPicture.Instance.AnchorPoint = Vector2.new(1, 0.5)
	addPicture.Instance.Position = UDim2.new(1, -46, 0.5, 0)
	local plus = addPicture.Instance:FindFirstChild("Icon")
	if plus and plus:IsA("ImageLabel") then
		plus.Visible = false -- the atlas has no picture icon, so it is drawn
	end
	PictureIcon.new(24, nil, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Parent = addPicture.Instance,
	})
	local function showPictureButton()
		local room = ReplicatedStorage:FindFirstChild("HR_Room")
		local off = room ~= nil and room:GetAttribute(PictureRules.OFF_ATTRIBUTE) == true
		local shown = not off and PicturePicker.access() ~= "none"
		addPicture.Instance.Visible = shown
		input.Size = UDim2.new(1, if shown then -102 else -62, 1, 0)
	end
	PicturePicker.watchAccess(showPictureButton)
	task.spawn(function()
		local room = ReplicatedStorage:WaitForChild("HR_Room", 30)
		if room then
			room:GetAttributeChangedSignal(PictureRules.OFF_ATTRIBUTE):Connect(showPictureButton)
			showPictureButton()
		end
	end)
	showPictureButton()

	local inputBar: Frame = Create("Frame", {
		Name = "InputBar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, INPUT_H),
		BackgroundColor3 = Theme.Color.Panel,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(),
			ring,
			input,
			addPicture.Instance,
			send.Instance,
		},
	})

	local bannerText = shadowed(Style.text("Meta", "", {
		Name = "Replying",
		RichText = true,
		AutomaticSize = Enum.AutomaticSize.None,
		Position = UDim2.fromOffset(14, 0),
		Size = UDim2.new(1, -48, 1, 0),
		TextTruncate = Enum.TextTruncate.AtEnd,
		TextColor3 = Theme.Color.TextMuted,
	}))
	local cancelReply =
		IconButton.new({ icon = "x", accessibleName = "CancelReply", variant = "ghost", size = 26 })
	cancelReply.Instance.AnchorPoint = Vector2.new(1, 0.5)
	cancelReply.Instance.Position = UDim2.new(1, -4, 0.5, 0)
	local banner: Frame = Create("Frame", {
		Name = "ReplyBanner",
		Visible = false,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -(INPUT_H + 4)),
		Size = UDim2.new(1, 0, 0, BANNER_H),
		BackgroundColor3 = Theme.Color.Base,
		BackgroundTransparency = 0.25,
		Children = { Style.corner(Theme.Radius.Control), bannerText, cancelReply.Instance },
	})

	local root: Frame = Create("Frame", {
		Name = "Chat",
		AnchorPoint = Vector2.new(1, 1),
		BackgroundTransparency = 1,
		Children = { list, banner, inputBar },
		Parent = Layers.get().Main,
	})
	-- Scales from the bottom-right corner, so the input bar stays docked there. The scale
	-- shrinks the height too, so divide it out or small screens lose the top of the column.
	Layers.applyScale(root)
	local backing = Create("Frame", {
		Name = "Backing",
		Visible = false,
		BackgroundColor3 = Theme.Color.Base,
		BackgroundTransparency = 0.3,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, -6, 1, 6),
		ZIndex = 0,
		Active = true, -- taps between messages don't reach the buttons underneath
		Children = { Style.corner(Theme.Radius.Panel) },
		Parent = root,
	})
	-- On a phone the open column lies over the table, so it gets a backing, only as tall
	-- as the messages (see `fit`).
	local function layOut()
		local scale = Layers.Scale:get()
		local phone = Viewport.isPhone()
		local top = if phone then PHONE_TOP_OFFSET else TOP_OFFSET
		root.Size = UDim2.new(0, width, 1 / scale, -(top + BOTTOM_OFFSET) / scale)
		root.Position =
			UDim2.new(1, Layers.Edge:get().Y - (if phone then 4 else Theme.Space.M), 1, -BOTTOM_OFFSET)
		root.ZIndex = if phone then 5 else 1
		backing.Visible = phone
		ScreenState.ChatWidth:set(if root.Visible and not phone then width * scale + Theme.Space.M else 0)
	end
	Layers.Scale.Changed:Connect(layOut)
	Layers.Edge.Changed:Connect(layOut)
	Viewport.Breakpoint.Changed:Connect(layOut)
	root:GetPropertyChangedSignal("Visible"):Connect(layOut)
	layOut()

	---------------------------------------------------------------- scrolling
	-- Follow new messages while the reader is at the bottom; stop when they scroll up.
	local stick = true
	local function maxScroll(): number
		return math.max(0, column.AbsoluteSize.Y - list.AbsoluteWindowSize.Y)
	end
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		stick = list.CanvasPosition.Y >= maxScroll() - 24
	end)
	local function follow()
		if stick then
			list.CanvasPosition = Vector2.new(0, maxScroll())
		end
	end
	-- Absolute sizes are in screen pixels; offsets are multiplied by the column's UIScale.
	local function fit()
		local wasStuck = stick -- resizing the canvas can move CanvasPosition
		local scale = Layers.Scale:get()
		local height, window = column.AbsoluteSize.Y, list.AbsoluteWindowSize.Y
		column.Position = UDim2.fromOffset(0, math.max(0, window - height) / scale)
		list.CanvasSize = UDim2.fromOffset(0, height / scale)
		local below = root.AbsoluteSize.Y - list.AbsoluteSize.Y -- input bar and reply banner
		backing.Size = UDim2.new(1, 12, 0, (math.min(height, window) + below) / scale + 12)
		stick = wasStuck
		follow()
	end
	column:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	list:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fit)
	fit()

	---------------------------------------------------------------- reply state
	local records: { [string]: Record } = {}
	local replyTo: string? = nil

	local function setReply(id: string?)
		local record = id and records[id]
		replyTo = if record then id else nil
		banner.Visible = record ~= nil
		list.Size = UDim2.new(1, 0, 1, -(INPUT_H + 8 + (if record then BANNER_H + 4 else 0)))
		if record then
			local safe = string.gsub(record.name, "[<>&]", "")
			local whose = if record.image then "'s picture" else ""
			bannerText.Text = `Replying to <b>{safe}</b>{whose}`
			input:CaptureFocus()
		end
		task.defer(follow)
	end
	cancelReply.Activated:Connect(function()
		setReply(nil)
	end)
	addPicture.Activated:Connect(function()
		local key = replyTo
		local record = key and records[key]
		PicturePanel.open(if key and record
			then {
				key = key,
				name = record.name,
				sent = function()
					if replyTo == key then
						setReply(nil)
					end
				end,
			}
			else nil)
	end)

	---------------------------------------------------------------- rows
	local order = 0
	local rows: { { frame: GuiObject, id: string? } } = {}
	local last: { userId: number, at: number }? = nil

	local function forget(id: string?)
		if id then
			records[id] = nil
			if replyTo == id then
				setReply(nil)
			end
		end
	end

	local function push(row: GuiObject, id: string?)
		order += 1
		row.LayoutOrder = order
		row.Parent = column
		table.insert(rows, { frame = row, id = id })
		while #rows > MAX_ROWS do
			local oldest = table.remove(rows, 1)
			if oldest then
				forget(oldest.id)
				oldest.frame:Destroy()
			end
		end
	end

	local function systemLine(text: string, color: Color3?)
		last = nil
		push(Create("Frame", {
			Name = "System",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(ROW_W, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				Style.padding(3, ROW_PAD_X, 3, ROW_PAD_X),
				shadowed(Style.text("Meta", `{clock()}  ·  {text}`, {
					Size = UDim2.fromOffset(ROW_W - ROW_PAD_X * 2, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					TextWrapped = true,
					TextColor3 = color or Theme.Color.TextMuted,
				})),
			},
		}))
	end

	local function nameColor(userId: number): Color3
		if userId ~= 0 and userId == hostUserId() then
			return Theme.Color.Gold
		elseif userId == localPlayer.UserId then
			return Theme.Color.PurpleSoft
		end
		return Theme.Color.Text
	end

	-- Quotes of pictures, by the picture's key, so removing a picture takes it out of them too.
	local pictureQuotes: { [string]: { () -> () } } = {}

	-- The compact quoted strip above a reply: small avatar, name, quoted text or picture.
	local function quoteStrip(key: string, quoted: Record, toMe: boolean): Frame
		local lineColor = if toMe then Theme.Color.Gold else Theme.Color.Line
		local words = Style.text("Meta", quoted.text, {
			LayoutOrder = 3,
			AutomaticSize = Enum.AutomaticSize.None,
			Size = UDim2.fromOffset(0, 22),
			TextTruncate = Enum.TextTruncate.AtEnd,
			-- takes the width the name leaves, so long quotes end in "..."
			Children = { Create("UIFlexItem", { FlexMode = Enum.UIFlexMode.Fill }) },
		})
		local thumb = if quoted.image
			then Create("ImageLabel", {
				Name = "Thumb",
				LayoutOrder = 2,
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(18, 18),
				Image = PictureRules.thumb(quoted.image, true),
				ScaleType = Enum.ScaleType.Crop,
				Children = { Style.corner(4) },
			})
			else nil
		if thumb then
			pictureQuotes[key] = pictureQuotes[key] or {}
			table.insert(pictureQuotes[key], function()
				thumb:Destroy()
				words.Text = "Picture removed"
			end)
		end
		return Create("Frame", {
			Name = "Quote",
			LayoutOrder = 0,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(ROW_W - ROW_PAD_X * 2, 22),
			Children = {
				-- the little elbow line from the avatar column up to the quote
				Create("Frame", {
					Name = "Elbow",
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(AVATAR / 2, 11),
					Size = UDim2.fromOffset(GUTTER - AVATAR / 2 - 4, 11),
					Children = {
						Create("Frame", {
							BackgroundColor3 = lineColor,
							BorderSizePixel = 0,
							Size = UDim2.new(1, 0, 0, 2),
						}),
						Create("Frame", {
							BackgroundColor3 = lineColor,
							BorderSizePixel = 0,
							Size = UDim2.new(0, 2, 1, 0),
						}),
					},
				}),
				Create("Frame", {
					Name = "Strip",
					Position = UDim2.fromOffset(GUTTER, 0),
					Size = UDim2.fromOffset(TEXT_W, 22),
					BackgroundColor3 = Theme.Color.Base,
					BackgroundTransparency = 0.35,
					ClipsDescendants = true,
					Children = {
						Style.corner(Theme.Radius.Pill),
						if toMe then Style.stroke(Theme.Color.Gold) else nil,
						Style.padding(0, 10, 0, 4),
						Style.list(
							Enum.FillDirection.Horizontal,
							6,
							Enum.HorizontalAlignment.Left,
							Enum.VerticalAlignment.Center
						),
						Avatar.new({ userId = quoted.userId, size = 16, layoutOrder = 0 }).Instance,
						Style.text("Meta", quoted.name, {
							LayoutOrder = 1,
							FontFace = Theme.Font.BodyStrong,
							TextColor3 = quoted.color,
						}),
						thumb,
						words,
					},
				}),
			},
		})
	end

	-- Name and time above a message.
	local function messageHeader(name: string, color: Color3): Frame
		return Create("Frame", {
			Name = "Header",
			LayoutOrder = 1,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(TEXT_W, 18),
			Children = {
				Style.list(
					Enum.FillDirection.Horizontal,
					6,
					Enum.HorizontalAlignment.Left,
					Enum.VerticalAlignment.Center
				),
				if color == Theme.Color.Gold
					then Style.icon("crown", 14, Theme.Color.Gold, { LayoutOrder = 0 })
					else nil,
				shadowed(
					Style.text("BodyStrong", name, { Name = "UserName", LayoutOrder = 1, TextColor3 = color })
				),
				shadowed(Style.text("Meta", clock(), { LayoutOrder = 2 })),
			},
		})
	end

	-- A small button over a hovered row.
	local function floatingPill(text: string, layoutOrder: number): TextButton
		return Create("TextButton", {
			Name = text,
			LayoutOrder = layoutOrder,
			Size = UDim2.fromOffset(0, pillHeight),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = Theme.Color.CardRaised,
			AutoButtonColor = true,
			FontFace = Theme.Font.BodyStrong,
			TextSize = Theme.TextSize.Meta,
			TextColor3 = Theme.Color.Text,
			Text = text,
			Children = {
				Style.corner(Theme.Radius.Pill),
				Style.padding(0, 14, 0, 14),
				Style.stroke(Theme.Color.Line),
			},
		})
	end

	local closeOpen: (() -> ())? = nil -- hides the buttons a tap has brought up

	type RowProps = {
		id: string, -- its key in `records`
		stack: GuiObject, -- what follows the finger
		toMe: boolean,
		continued: boolean, -- a bare line of text under the same name
		mayRemove: (() -> boolean)?,
		remove: (() -> ())?,
	}
	-- A row that can be answered. Mouse: hover shows its buttons and a click replies. Touch: a
	-- swipe to the left replies and a tap shows the buttons.
	local function replyRow(name: string, props: RowProps): ImageButton
		local restAlpha = if props.toMe then 0.78 else 1
		local stack = props.stack
		local reply = floatingPill("Reply", 1)
		local remove = if props.remove then floatingPill("Remove", 2) else nil
		local buttons = Create("Frame", {
			Name = "Buttons",
			Visible = false,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(1, if props.continued then 0.5 else 0),
			Position = UDim2.fromScale(1, if props.continued then 0.5 else 0),
			Size = UDim2.fromOffset(0, pillHeight),
			AutomaticSize = Enum.AutomaticSize.X,
			Children = { Style.list(Enum.FillDirection.Horizontal, 6), reply, remove },
		})
		-- Fades in behind a message that is being swiped.
		local hint = Style.text("BodyStrong", "Reply", {
			Name = "SwipeHint",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			TextSize = 20,
			TextColor3 = Theme.Color.GoldBright,
			TextStrokeColor3 = SHADOW,
			TextStrokeTransparency = 1,
			TextTransparency = 1,
		})
		local function showHint(amount: number)
			hint.TextTransparency = 1 - amount
			hint.TextStrokeTransparency = 1 - amount * (1 - SHADOW_T)
		end
		local row: ImageButton = Create("ImageButton", {
			Name = name,
			AutoButtonColor = false,
			Image = "",
			BackgroundColor3 = if props.toMe then Theme.Color.Gold else Theme.Color.Base,
			BackgroundTransparency = restAlpha,
			Size = UDim2.fromOffset(ROW_W, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				Style.corner(Theme.Radius.Control),
				if props.toMe then Style.stroke(Theme.Color.Gold, 2) else nil,
				Style.padding(
					if props.continued then bareLine else 5,
					ROW_PAD_X,
					if props.continued then bareLine else 3,
					ROW_PAD_X
				),
				stack,
				-- Lies over the row, so what is in it never changes the row's height.
				Create("Frame", {
					Name = "Over",
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 3,
					Children = { buttons, hint },
				}),
			},
		})

		local function setHover(on: boolean)
			row.BackgroundTransparency = if on then (if props.toMe then 0.65 else 0.45) else restAlpha
			row.ZIndex = if on then 2 else 1 -- the buttons can be taller than a one-line row
			if remove and props.mayRemove then
				remove.Visible = props.mayRemove()
			end
			buttons.Visible = on
		end
		local function close()
			setHover(false)
		end
		local function answer()
			setHover(false)
			setReply(props.id)
		end
		local function byTouch(): boolean
			return touchOnly or UserInputService:GetLastInputType() == Enum.UserInputType.Touch
		end

		row.MouseEnter:Connect(function()
			if not byTouch() then
				setHover(true)
			end
		end)
		row.MouseLeave:Connect(function()
			if not byTouch() then
				setHover(false)
			end
		end)

		local swiped = false
		row.InputBegan:Connect(function(touch: InputObject)
			if touch.UserInputType ~= Enum.UserInputType.Touch then
				return
			end
			swiped = false
			local start = touch.Position
			local pull = 0
			local connections: { RBXScriptConnection } = {}
			local function stop()
				for _, connection in connections do
					connection:Disconnect()
				end
			end
			table.insert(
				connections,
				UserInputService.TouchMoved:Connect(function(moved)
					if moved ~= touch then
						return
					end
					local delta = moved.Position - start
					if not swiped then
						local gesture = ReplyRules.gesture(delta.X, delta.Y)
						if gesture == "scroll" then
							stop()
						end
						if gesture ~= "swipe" then
							return
						end
						swiped = true
						list.ScrollingEnabled = false
					end
					pull = math.clamp(-delta.X, 0, ReplyRules.SWIPE_MAX)
					stack.Position = UDim2.fromOffset(-pull / Layers.Scale:get(), 0)
					showHint(math.min(pull / ReplyRules.SWIPE_COMMIT, 1))
				end)
			)
			table.insert(
				connections,
				UserInputService.TouchEnded:Connect(function(ended)
					if ended ~= touch then
						return
					end
					stop()
					if not swiped then
						return
					end
					list.ScrollingEnabled = true
					showHint(0)
					TweenService:Create(stack, SWIPE_BACK, { Position = UDim2.new() }):Play()
					if pull >= ReplyRules.SWIPE_COMMIT then
						task.defer(answer) -- after the touch, or it takes the focus away again
					end
				end)
			)
		end)

		row.Activated:Connect(function()
			if not byTouch() then
				answer()
			elseif not swiped then
				local opening = not buttons.Visible
				if closeOpen then
					closeOpen()
				end
				closeOpen = if opening then close else nil
				setHover(opening)
			end
		end)
		reply.Activated:Connect(answer)
		if remove and props.remove then
			remove.Activated:Connect(props.remove)
		end
		return row
	end

	local function userLine(id: string, userId: number, name: string, text: string, replyKey: string?)
		local now = os.clock()
		local quoted = replyKey and records[replyKey]
		local continued = quoted == nil
			and last ~= nil
			and last.userId == userId
			and now - last.at < GROUP_SECONDS
		last = { userId = userId, at = now }
		local color = nameColor(userId)
		local toMe = quoted ~= nil and quoted.userId == localPlayer.UserId
		records[id] = { userId = userId, name = name, text = text, color = color }

		local content: Frame = Create("Frame", {
			Name = "Content",
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(GUTTER, 0),
			Size = UDim2.fromOffset(TEXT_W, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }),
				if continued then nil else messageHeader(name, color),
				shadowed(Style.text("Body", text, {
					Name = "Text",
					LayoutOrder = 2,
					Size = UDim2.fromOffset(TEXT_W, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					TextWrapped = true,
					TextYAlignment = Enum.TextYAlignment.Top,
					TextColor3 = if toMe then Theme.Color.GoldSoft else Theme.Color.Text,
				})),
			},
		})

		local avatarFrame = if continued
			then nil
			else Avatar.new({
				userId = userId,
				size = AVATAR,
			}).Instance
		local main: Frame = Create("Frame", {
			Name = "Main",
			LayoutOrder = 1,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(ROW_W - ROW_PAD_X * 2, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				if continued then nil else avatarFrame,
				content,
			},
		})

		-- Name and avatar open the player's profile card.
		if not continued then
			if avatarFrame then
				ProfileCard.attach(avatarFrame, userId)
			end
			local header = content:FindFirstChild("Header")
			local nameLabel = header and header:FindFirstChild("UserName")
			if nameLabel and nameLabel:IsA("GuiObject") then
				ProfileCard.attach(nameLabel, userId)
			end
		end

		-- The quote and the message.
		local stack: Frame = Create("Frame", {
			Name = "Stack",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(ROW_W - ROW_PAD_X * 2, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }),
				if replyKey and quoted then quoteStrip(replyKey, quoted, toMe) else nil,
				main,
			},
		})
		push(replyRow("Message", { id = id, stack = stack, toMe = toMe, continued = continued }), id)
	end

	-- A picture someone posted (ChatPictures).
	type Posted = { number: number, by: number, display: string, image: number, reply: string? }
	local function pictureLine(data: Posted)
		last = nil
		local id = ReplyRules.pictureKey(data.number)
		local color = nameColor(data.by)
		local quoted = data.reply and records[data.reply]
		local toMe = quoted ~= nil and quoted.userId == localPlayer.UserId
		records[id] =
			{ userId = data.by, name = data.display, text = "Picture", color = color, image = data.image }
		local avatar = Avatar.new({ userId = data.by, size = AVATAR }).Instance
		local header = messageHeader(data.display, color)
		local stack = Create("Frame", {
			Name = "Stack",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(ROW_W - ROW_PAD_X * 2, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				Style.list(Enum.FillDirection.Vertical, 2),
				if data.reply and quoted then quoteStrip(data.reply, quoted, toMe) else nil,
				Create("Frame", {
					Name = "Main",
					LayoutOrder = 1,
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(ROW_W - ROW_PAD_X * 2, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					Children = {
						avatar,
						Create("Frame", {
							Name = "Content",
							BackgroundTransparency = 1,
							Position = UDim2.fromOffset(GUTTER, 0),
							Size = UDim2.fromOffset(TEXT_W, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							Children = {
								Style.list(Enum.FillDirection.Vertical, 4),
								header,
								Picture.new(data.image, math.min(PICTURE, TEXT_W), { LayoutOrder = 2 }),
							},
						}),
					},
				}),
			},
		})
		ProfileCard.attach(avatar, data.by)
		ProfileCard.attach(header:FindFirstChild("UserName"), data.by)
		local row = replyRow(id, {
			id = id,
			stack = stack,
			toMe = toMe,
			continued = false,
			mayRemove = function()
				local isMod = localPlayer:GetAttribute("HR_Mod") == true
				return PictureRules.mayRemove(localPlayer.UserId, isMod, hostUserId(), data.by)
			end,
			remove = function()
				local ok, result = pcall(NetClient.invoke, "Picture_Remove", data.number)
				if not (ok and type(result) == "table" and result.ok) then
					local message = if ok and type(result) == "table" then result.message else nil
					Toast.show(message or "That didn't work. Try again in a moment.", "error", 3)
				end
			end,
		})
		push(row, id)
	end

	local function dropRow(name: string)
		for i = #rows, 1, -1 do
			if rows[i].frame.Name == name then
				local dropped = table.remove(rows, i)
				if dropped then
					forget(dropped.id)
					dropped.frame:Destroy()
				end
			end
		end
	end

	NetClient.on("Picture_Show", function(data: Posted)
		if not ProfilePanel.blockedUsers()[data.by] then
			pictureLine(data)
			if data.by ~= localPlayer.UserId then
				received:Fire()
			end
		end
	end)
	NetClient.on("Picture_Gone", function(number: number)
		local id = ReplyRules.pictureKey(number)
		dropRow(id)
		for _, clear in (pictureQuotes[id] or {}) :: { () -> () } do
			clear()
		end
		pictureQuotes[id] = nil
	end)

	-- A new profile comment: a white card with the writer, whose profile, the text and badge.
	type Announcement = {
		userId: number,
		target: string,
		by: number,
		display: string,
		badge: string,
		text: string,
		image: number?,
	}
	local function commentLine(data: Announcement)
		local badge = BoardRules.badge(data.badge)
		if not badge then
			return
		end
		last = nil
		local dark, soft = Theme.Color.Base, Theme.Color.Line
		local avatar = Avatar.new({ userId = data.by, size = AVATAR }).Instance
		local whose = if data.userId == localPlayer.UserId then "your" else `{data.target}'s`
		local row: ImageButton = Create("ImageButton", {
			Name = `Comment_{data.userId}_{data.by}`,
			AutoButtonColor = false,
			Image = "",
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromOffset(ROW_W, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Children = {
				Style.corner(Theme.Radius.Control),
				Style.padding(8, ROW_PAD_X, 8, ROW_PAD_X),
				avatar,
				Create("Frame", {
					Name = "Content",
					BackgroundTransparency = 1,
					Position = UDim2.fromOffset(GUTTER, 0),
					Size = UDim2.fromOffset(TEXT_W, 0),
					AutomaticSize = Enum.AutomaticSize.Y,
					Children = {
						Style.list(Enum.FillDirection.Vertical, 3),
						Style.text("BodyStrong", data.display, { LayoutOrder = 1, TextColor3 = dark }),
						Style.text("Meta", `commented on {whose} profile`, {
							LayoutOrder = 2,
							TextColor3 = soft,
							Size = UDim2.fromOffset(TEXT_W, 0),
							AutomaticSize = Enum.AutomaticSize.Y,
							TextWrapped = true,
						}),
						if data.text ~= ""
							then Style.text("Body", data.text, {
								Name = "Text",
								LayoutOrder = 3,
								Size = UDim2.fromOffset(TEXT_W, 0),
								AutomaticSize = Enum.AutomaticSize.Y,
								TextWrapped = true,
								TextColor3 = dark,
							})
							else nil,
						if data.image
							then Picture.new(data.image, math.min(PICTURE, TEXT_W), { LayoutOrder = 4 })
							else nil,
						Create("Frame", {
							Name = "Badge",
							LayoutOrder = 5,
							BackgroundTransparency = 1,
							Size = UDim2.fromOffset(TEXT_W, 20),
							Children = {
								Style.list(
									Enum.FillDirection.Horizontal,
									6,
									Enum.HorizontalAlignment.Left,
									Enum.VerticalAlignment.Center
								),
								Style.art(badge.art, 20, { LayoutOrder = 1 }),
								Style.text("BodyStrong", badge.name, { LayoutOrder = 2, TextColor3 = dark }),
								Style.text("BodyStrong", `{BoardRules.signed(badge.karma)} karma`, {
									LayoutOrder = 3,
									TextColor3 = if badge.karma < 0 then Theme.Color.Danger else soft,
								}),
							},
						}),
					},
				}),
			},
		})
		row.Activated:Connect(function()
			if Players:GetPlayerByUserId(data.userId) then
				ProfilePanel.open(data.userId)
			else
				Toast.show(`{data.target} has left the room.`, "info", 3)
			end
		end)
		ProfileCard.attach(avatar, data.by)
		shiny(row)
		push(row)
	end

	NetClient.on("Board_Announce", function(data: Announcement)
		commentLine(data)
		Sfx.jingle()
		if data.by ~= localPlayer.UserId then
			received:Fire()
		end
	end)
	NetClient.on("Board_Retract", function(userId: number, by: number)
		dropRow(`Comment_{userId}_{by}`)
	end)

	---------------------------------------------------------------- TextChatService
	TextChatService.MessageReceived:Connect(function(message: TextChatMessage)
		if message.Status ~= Enum.TextChatMessageStatus.Success then
			return
		end
		local source = message.TextSource
		if source then
			local player = Players:GetPlayerByUserId(source.UserId)
			local name = if player then player.DisplayName else source.Name
			userLine(message.MessageId, source.UserId, name, message.Text, ReplyRules.read(message.Metadata))
			if source.UserId ~= localPlayer.UserId then
				received:Fire()
			end
		else
			systemLine(plain(message.Text))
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
		local metadata = if replyTo then ReplyRules.metadata(replyTo) else nil
		input.Text = ""
		setReply(nil)
		sending = true
		stick = true
		follow()
		task.spawn(function()
			local ok, result = pcall(function()
				if metadata then
					return channel:SendAsync(text, metadata)
				end
				return channel:SendAsync(text)
			end)
			sending = false
			if not ok then
				systemLine("That message couldn't be sent.", Theme.Color.DangerSoft)
			elseif
				result
				and result.Status == Enum.TextChatMessageStatus.InvalidTextChannelPermissions
				and localPlayer:GetAttribute("HR_ChatMuted") == true
			then
				systemLine("You're muted in chat.", Theme.Color.DangerSoft)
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
		ring.Color = Theme.Color.Gold
		ring.Thickness = Theme.Size.RimWidth
		if enterPressed then
			submit()
		end
	end)
	input.Focused:Connect(function()
		ring.Color = Theme.Color.Text
		ring.Thickness = Theme.Size.FocusStrokeWidth
	end)
	send.Activated:Connect(submit)

	UserInputService.InputBegan:Connect(function(key, processed)
		if not processed and key.KeyCode == Enum.KeyCode.Slash and root.Visible then
			task.defer(function()
				input:CaptureFocus()
				input.Text = string.gsub(input.Text, "/$", "")
			end)
		elseif key.KeyCode == Enum.KeyCode.Escape and replyTo then
			setReply(nil)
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
	-- Chip-shop purchases in this room ("aydenfart bought the Gold Nameplate").
	NetClient.on("Shop_Announce", function(text: string)
		if type(text) == "string" then
			systemLine(text, Theme.Color.GoldSoft)
		end
	end)

	-- Mutes, kicks and bans by the host or a mod.
	NetClient.on("Moderation_Announce", function(text: string, bad: boolean)
		if type(text) == "string" then
			systemLine(text, if bad then Theme.Color.DangerSoft else nil)
		end
	end)

	local self = { Instance = root, VisibilityChanged = visibilityChanged, Received = received } :: ChatPanel

	function self:setVisible(visible: boolean)
		if root.Visible ~= visible then
			root.Visible = visible
			visibilityChanged:Fire(visible)
		end
	end

	function self:isVisible(): boolean
		return root.Visible
	end

	function self:isTyping(): boolean
		return input:IsFocused() or input.Text ~= ""
	end

	return self
end

return ChatPanel
