--!nonstrict
-- A player's full profile, opened from their small card (ProfileCard): karma, comments,
-- rank, stats and bio. One panel with four pages:
--   profile   the overview, with their newest comment
--   comments  every comment, newest or top first
--   write     leave a comment: pick a badge (it sets the karma and the price) and write,
--             with a picture if you like (PicturePicker)
--   bio       edit your own bio
-- Everything is decided by the server (BoardService; rules in Shared/Social/BoardRules).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local BoardRules = require(ReplicatedStorage.Shared.Social.BoardRules)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local EconomyRules = require(ReplicatedStorage.Shared.Economy.EconomyRules)
local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Interact = require(script.Parent.Parent.Core.Interact)
local Motion = require(script.Parent.Parent.Core.Motion)
local CosmeticStyle = require(script.Parent.Parent.Core.CosmeticStyle)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Button = require(script.Parent.Parent.Components.Button)
local Panel = require(script.Parent.Parent.Components.Panel)
local Picture = require(script.Parent.Parent.Components.Picture)
local PicturePicker = require(script.Parent.Parent.Components.PicturePicker)
local Skeleton = require(script.Parent.Parent.Components.Skeleton)
local Tabs = require(script.Parent.Parent.Components.Tabs)
local Toast = require(script.Parent.Parent.Components.Toast)
local PanelHost = require(script.Parent.PanelHost)
local ShopPanel = require(script.Parent.ShopPanel)
local CustomizePanel = require(script.Parent.CustomizePanel)

local ProfilePanel = {}

local WIDTH = 480
local GAP = 8
local FAILED = "That didn't work. Try again in a moment."
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

type Page = "profile" | "comments" | "write" | "bio"

local localPlayer = Players.LocalPlayer
local panel: Panel.Panel? = nil
local shownUser = 0
local shownName = "Player"
local page: Page = "profile"
local cameFrom: Page = "profile" -- where the write page goes back to
local token = 0 -- changes whenever another page or player is shown
local boardData: any = nil -- last Board_Get answer for shownUser
local sort: BoardRules.Sort = "new"
local drafts: { [number]: { text: string, badge: string, image: number? } } = {}
local show: (Page) -> ()

local function isMe(): boolean
	return shownUser == localPlayer.UserId
end

-- Calls the server. Returns its answer, or nil after showing what went wrong.
local function ask(name: string, quiet: boolean?, ...: any): any
	local ok, result = pcall(NetClient.invoke, name, ...)
	if ok and type(result) == "table" and result.ok then
		return result
	end
	if not quiet then
		local message = if ok
				and type(result) == "table"
				and type(result.message) == "string"
			then result.message
			else FAILED
		Toast.show(message, "error", 4)
	end
	return nil
end

local function dateText(at: number): string
	local date = os.date("*t", at)
	return `{date.day} {MONTHS[date.month]} {date.year}`
end

-- The people this player blocked on Roblox. The chat uses it too.
local function blockedUsers(): { [number]: boolean }
	local set = {}
	local ok, ids = pcall(StarterGui.GetCore, StarterGui, "GetBlockedUserIds")
	if ok and type(ids) == "table" then
		for _, id in ids do
			set[id] = true
		end
	end
	return set
end

ProfilePanel.blockedUsers = blockedUsers

---------------------------------------------------------------- pieces

local function block(props: { [string]: any }): Frame
	local children = props.Children
	props.Children = nil
	props.BackgroundColor3 = props.BackgroundColor3 or Theme.Color.Card
	props.Size = props.Size or UDim2.fromScale(1, 0)
	local frame = Create("Frame", props)
	Style.corner(Theme.Radius.Card).Parent = frame
	Chunky.rim().Parent = frame
	for _, child in children do
		child.Parent = frame
	end
	return frame
end

-- A big number with a small caption, and an art icon in front.
local function numberTile(art: string, caption: string, value: string, gold: boolean): Frame
	local tile = Create("Frame", {
		Name = caption,
		BackgroundColor3 = if gold then Theme.Color.GoldBright else Theme.Color.ButtonDark,
		Size = UDim2.new(0.5, -GAP / 2, 1, 0),
		Children = {
			Style.corner(Theme.Radius.Card),
			Create("Frame", {
				Name = "Icon",
				BackgroundColor3 = Theme.Color.Panel,
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, 12, 0.5, -1),
				Size = UDim2.fromOffset(44, 44),
				Children = {
					Style.corner(Theme.Radius.Control),
					Chunky.outline(2),
					Style.art(art, 32, {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					}),
				},
			}),
			Create("Frame", {
				Name = "Text",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(68, 0),
				Size = UDim2.new(1, -76, 1, -2),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						1,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					Style.text("Label", string.upper(caption), {
						LayoutOrder = 1,
						TextColor3 = if gold then Theme.Color.TextOnGold else Theme.Color.TextMuted,
					}),
					Style.text("Title", value, {
						LayoutOrder = 2,
						TextSize = 24,
						Children = { Chunky.ink(nil, 2) },
					}),
				},
			}),
		},
	})
	Chunky.dress(tile, if gold then Theme.Color.GoldSoft else nil, true)
	return tile
end

-- A row of small figures with captions, split by thin lines.
local function strip(cells: { { caption: string, value: string, color: Color3? } }, order: number): Frame
	local children = {}
	for i, cell in cells do
		table.insert(
			children,
			Create("Frame", {
				Name = cell.caption,
				BackgroundTransparency = 1,
				Position = UDim2.fromScale((i - 1) / #cells, 0),
				Size = UDim2.fromScale(1 / #cells, 1),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						2,
						Enum.HorizontalAlignment.Center,
						Enum.VerticalAlignment.Center
					),
					Style.text("Heading", cell.value, {
						LayoutOrder = 1,
						TextSize = 16,
						TextColor3 = cell.color or Theme.Color.Text,
					}),
					Style.text("Label", string.upper(cell.caption), { LayoutOrder = 2 }),
				},
			})
		)
		if i > 1 then
			table.insert(
				children,
				Create("Frame", {
					Name = "Line",
					BackgroundColor3 = Theme.Color.Rim,
					BorderSizePixel = 0,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale((i - 1) / #cells, 0.5),
					Size = UDim2.new(0, 2, 0.5, 0),
				})
			)
		end
	end
	return block({ Name = "Strip", Size = UDim2.new(1, 0, 0, 54), LayoutOrder = order, Children = children })
end

-- A bright band that sweeps along the XP bar, over and over.
local function shine(): Frame
	local clear = NumberSequenceKeypoint.new
	local gradient = Create("UIGradient", {
		Transparency = NumberSequence.new({
			clear(0, 1),
			clear(0.4, 1),
			clear(0.5, 0.35),
			clear(0.6, 1),
			clear(1, 1),
		}),
		Offset = Vector2.new(-1, 0),
	})
	TweenService:Create(
		gradient,
		TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 0.6),
		{ Offset = Vector2.new(1, 0) }
	):Play()
	return Create("Frame", {
		Name = "Shine",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Children = { Style.corner(Theme.Radius.Pill), gradient },
	})
end

-- Picture, name and @name, with rank, level and the XP line.
local function header(order: number): Frame
	local player = Players:GetPlayerByUserId(shownUser)
	local xp = player and player:GetAttribute("HR_XP")
	local prestige = player and player:GetAttribute("HR_Prestige")
	local level, into, need = EconomyRules.levelOf(if type(xp) == "number" then xp else 0)
	local rank = EconomyRules.rankOf(level)
	local levelText = `Level {level}`
	if type(prestige) == "number" and prestige > 0 then
		levelText ..= `  ·  {prestige} Prestige`
	end
	local titleItem = CosmeticStyle.item(shownUser, "title")
	local hasTitle = titleItem.id ~= Cosmetics.DEFAULT.title
	local title = Style.text("BodyStrong", `·  {titleItem.name}`, { LayoutOrder = 2, Visible = hasTitle })
	if hasTitle then
		CosmeticStyle.paint(title, titleItem)
	end
	local function line(layoutOrder: number, children: { any }): Frame
		table.insert(children, Style.list(Enum.FillDirection.Horizontal, 6))
		return Create("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.XY,
			LayoutOrder = layoutOrder,
			Children = children,
		})
	end
	return block({
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 120),
		LayoutOrder = order,
		BackgroundColor3 = Theme.Color.CardRaised,
		Children = {
			Create("Frame", {
				Name = "Picture",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(14, 12),
				Size = UDim2.fromOffset(96, 96),
				Children = { Avatar.new({ userId = shownUser, size = 96, frame = true }).Instance },
			}),
			Create("Frame", {
				Name = "Names",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(126, 0),
				Size = UDim2.new(1, -140, 1, 0),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						4,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					Style.text("Title", shownName, {
						LayoutOrder = 1,
						TextSize = 24,
						AutomaticSize = Enum.AutomaticSize.None,
						Size = UDim2.new(1, 0, 0, 28),
						TextTruncate = Enum.TextTruncate.AtEnd,
						Children = { Chunky.ink(nil, 2) },
					}),
					line(2, {
						Style.text(
							"BodyStrong",
							if player then `@{player.Name}` else "",
							{ LayoutOrder = 1 }
						),
						title,
					}),
					line(3, {
						Style.text("BodyStrong", rank.name, {
							LayoutOrder = 1,
							TextColor3 = Color3.fromHex(rank.color),
						}),
						Style.text("BodyStrong", `·  {levelText}`, { LayoutOrder = 2 }),
						if player and player:GetAttribute("HR_VIP") == true
							then Style.text("BodyStrong", "·  VIP", {
								LayoutOrder = 3,
								TextColor3 = Theme.Color.GoldBright,
							})
							else nil,
					}),
					Create("Frame", {
						Name = "Xp",
						BackgroundColor3 = Theme.Color.Base,
						Size = UDim2.new(1, 0, 0, 5),
						LayoutOrder = 4,
						Children = {
							Style.corner(Theme.Radius.Pill),
							Create("Frame", {
								Name = "Fill",
								BackgroundColor3 = Theme.Color.PurpleBright,
								Size = UDim2.fromScale(math.clamp(into / need, 0, 1), 1),
								Children = { Style.corner(Theme.Radius.Pill), shine() },
							}),
						},
					}),
				},
			}),
		},
	})
end

local function note(text: string, order: number): TextLabel
	return Style.text("Meta", text, {
		Name = "Note",
		LayoutOrder = order,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.fromScale(1, 0),
		TextWrapped = true,
	})
end

local function karmaColor(karma: number): Color3
	return if karma < 0 then Theme.Color.DangerSoft else Theme.Color.GoldSoft
end

-- One thumb: an arrow with its count.
local function thumb(up: boolean, count: number, active: boolean, order: number, press: () -> ()): TextButton
	local color = if not active
		then Theme.Color.TextMuted
		elseif up then Theme.Color.GoldBright
		else Theme.Color.DangerSoft
	local arrow = Style.icon("chevron-down", 18, color, { LayoutOrder = 1 })
	if up then
		-- Flipped by reading the picture bottom to top (a list layout ignores Rotation).
		arrow.ImageRectOffset += Vector2.new(0, arrow.ImageRectSize.Y)
		arrow.ImageRectSize *= Vector2.new(1, -1)
	end
	local button = Create("TextButton", {
		Name = if up then "Up" else "Down",
		Text = "",
		BackgroundColor3 = Theme.Color.CardRaised,
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Children = {
			Style.corner(8),
			Chunky.rim(if active then color else nil),
			Style.padding(0, 10),
			Style.list(
				Enum.FillDirection.Horizontal,
				4,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
			arrow,
			Style.text("BodyStrong", tostring(count), { LayoutOrder = 2, TextColor3 = color }),
		},
	})
	Interact.attach(button, {
		hover = function(v)
			Motion.play(button, "Hover", {
				BackgroundColor3 = if v then Theme.Color.CardHover else Theme.Color.CardRaised,
			})
		end,
	})
	button.Activated:Connect(press)
	return button
end

local function commentCard(view: BoardRules.CommentView, order: number): Frame
	local owner = shownUser
	local badge = BoardRules.badge(view.badge) :: BoardRules.Badge
	local mine = view.by == localPlayer.UserId
	local footer = Create("Frame", {
		Name = "Footer",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 30),
		LayoutOrder = 5,
		Children = {
			Create("Frame", {
				Name = "Badge",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						6,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					Style.art(badge.art, 26, { LayoutOrder = 1 }),
					Style.text("BodyStrong", badge.name, { LayoutOrder = 2 }),
					Style.text("BodyStrong", `{BoardRules.signed(badge.karma)} karma`, {
						LayoutOrder = 3,
						TextColor3 = karmaColor(badge.karma),
					}),
				},
			}),
		},
	})
	local actions = Create("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = footer,
	})
	Style.list(
		Enum.FillDirection.Horizontal,
		6,
		Enum.HorizontalAlignment.Right,
		Enum.VerticalAlignment.Center
	).Parent =
		actions

	-- Remove: your own comments, and any on your own profile. Asks once more.
	if mine or isMe() then
		local label = Style.text("BodyStrong", "Remove", { TextColor3 = Theme.Color.DangerSoft })
		local button = Create("TextButton", {
			Name = "Remove",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(0, 1),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 1,
			Children = { Style.padding(0, 8), label },
			Parent = actions,
		})
		label.Size = UDim2.fromScale(0, 1)
		label.AutomaticSize = Enum.AutomaticSize.X
		local confirming, sending = false, false
		button.Activated:Connect(function()
			if sending then
				return
			elseif not confirming then
				confirming = true
				label.Text = "Tap to confirm"
				task.delay(3, function()
					confirming = false
					if label.Parent and not sending then
						label.Text = "Remove"
					end
				end)
				return
			end
			sending = true
			label.Text = "Removing…"
			if ask("Board_Remove", false, { userId = owner, by = view.by }) then
				Toast.show("Comment removed", "success", 2)
			else
				sending = false
				label.Text = "Remove"
			end
		end)
	end

	-- Thumbs change on screen at once and go back if the server says no.
	local up, down, own = view.up, view.down, view.mine
	local buttons: { TextButton } = {}
	local sending = false
	local drawThumbs: () -> ()
	local function react(value: number)
		if mine then
			Toast.show("You can't rate your own comment.", "info", 2)
			return
		elseif sending then
			return
		end
		sending = true
		local before = { up, down, own }
		local after = if own == value then 0 else value
		up += (if after == 1 then 1 else 0) - (if own == 1 then 1 else 0)
		down += (if after == -1 then 1 else 0) - (if own == -1 then 1 else 0)
		own = after
		drawThumbs()
		if not ask("Board_React", false, { userId = owner, by = view.by, value = after }) then
			up, down, own = before[1], before[2], before[3]
			if actions.Parent then
				drawThumbs()
			end
		end
		sending = false
	end
	drawThumbs = function()
		for _, button in buttons do
			button:Destroy()
		end
		buttons = {
			thumb(true, up, own == 1, 2, function()
				react(1)
			end),
			thumb(false, down, own == -1, 3, function()
				react(-1)
			end),
		}
		for _, button in buttons do
			button.Parent = actions
		end
	end
	drawThumbs()

	return block({
		Name = `Comment_{view.by}`,
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = order,
		Children = {
			Style.padding(12, 14),
			Style.list(Enum.FillDirection.Vertical, 8),
			Create("Frame", {
				Name = "Writer",
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 38),
				LayoutOrder = 1,
				Children = {
					Avatar.new({ userId = view.by, size = 38 }).Instance,
					Style.text("BodyStrong", view.display, {
						AutomaticSize = Enum.AutomaticSize.None,
						Position = UDim2.fromOffset(50, 1),
						Size = UDim2.new(1, -150, 0, 18),
						TextTruncate = Enum.TextTruncate.AtEnd,
					}),
					Style.text("Meta", `@{view.name}`, {
						AutomaticSize = Enum.AutomaticSize.None,
						Position = UDim2.fromOffset(50, 20),
						Size = UDim2.new(1, -150, 0, 16),
						TextTruncate = Enum.TextTruncate.AtEnd,
					}),
					Style.text("Meta", dateText(view.at), {
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.fromScale(1, 0),
						TextXAlignment = Enum.TextXAlignment.Right,
					}),
				},
			}),
			Style.text(
				"Body",
				if view.hidden then "Roblox's chat settings hide this player's words from you." else view.text,
				{
					Name = "Words",
					LayoutOrder = 2,
					AutomaticSize = Enum.AutomaticSize.Y,
					Size = UDim2.fromScale(1, 0),
					TextWrapped = true,
					TextColor3 = if view.hidden then Theme.Color.TextMuted else Theme.Color.Text,
					Visible = view.hidden == true or view.text ~= "",
				}
			),
			if view.image then Picture.new(view.image, 220, { LayoutOrder = 3 }) else nil,
			if view.imageHidden and not view.hidden
				then note("There's a picture here that Roblox doesn't show on your account.", 4)
				else nil,
			footer,
		},
	})
end

-- A few lines of text input with a counter.
local function textArea(placeholder: string, max: number, start: string, changed: (string) -> ()): Frame
	local rim = Chunky.rim()
	local counter = Style.text("Meta", "", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -10, 1, -6),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local box: TextBox = Create("TextBox", {
		Name = "Input",
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		FontFace = Theme.Font.Body,
		TextSize = Theme.TextSize.Body + 1,
		TextColor3 = Theme.Color.Text,
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.Color.TextMuted,
		Text = start,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Position = UDim2.fromOffset(14, 10),
		Size = UDim2.new(1, -28, 1, -34),
	})
	local function check()
		local length = utf8.len(box.Text)
		if length and length > max then
			box.Text = string.sub(box.Text, 1, (utf8.offset(box.Text, max + 1) :: number) - 1)
			return
		end
		counter.Text = `{length or 0}/{max}`
		changed(box.Text)
	end
	box:GetPropertyChangedSignal("Text"):Connect(check)
	box.Focused:Connect(function()
		rim.Color = Theme.Color.Gold
	end)
	box.FocusLost:Connect(function()
		rim.Color = Theme.Color.Rim
	end)
	counter.Text = `{utf8.len(start) or 0}/{max}`
	return Create("Frame", {
		Name = "TextArea",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, 96),
		Children = { Style.corner(Theme.Radius.Card), rim, box, counter },
	})
end

local function wideButton(text: string, variant: string, art: string?, order: number, run: () -> ()): any
	local button = Button.new({
		text = text,
		variant = variant,
		art = art,
		width = UDim.new(1, 0),
		layoutOrder = order,
	})
	button.Activated:Connect(run)
	return button
end

---------------------------------------------------------------- pages

local function clear(body: Instance)
	for _, child in body:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Lets an outside tap close the panel, except while there is something typed.
local function keepOpen(value: boolean)
	if panel then
		panel.keepOpen = value
	end
end

local function drawProfile(body: Instance, profile: any)
	clear(body)
	header(1).Parent = body
	local data = boardData
	local summary: BoardRules.Summary? = data and data.board
	if not summary then
		note("Karma and comments couldn't be loaded. Try again in a moment.", 2).Parent = body
	else
		local comments = numberTile("chat", "Comments", tostring(summary.comments), false)
		comments.Position = UDim2.new(0.5, GAP / 2, 0, 0)
		Style.icon("chevron-right", 24, Theme.Color.Text, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0),
			Parent = comments,
		})
		local open: TextButton = Create("TextButton", {
			Name = "Open",
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 5,
			Parent = comments,
		})
		Interact.attach(open, {
			hover = function(v)
				Motion.play(comments, "Hover", {
					BackgroundColor3 = if v
						then Theme.Color.ButtonDark:Lerp(Color3.new(1, 1, 1), 0.12)
						else Theme.Color.ButtonDark,
				})
			end,
		})
		open.Activated:Connect(function()
			show("comments")
		end)
		Create("Frame", {
			Name = "Tiles",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 68),
			LayoutOrder = 2,
			Children = {
				numberTile("star", "Karma", (BoardRules.signed(summary.karma):gsub("^%+", "")), true),
				comments,
			},
			Parent = body,
		})
		strip({
			{ caption = "Comments written", value = tostring(summary.written) },
			{
				caption = "Karma given",
				value = BoardRules.signed(summary.given),
				color = Theme.Color.GoldSoft,
			},
			{
				caption = "Karma taken",
				value = BoardRules.signed(-summary.taken),
				color = Theme.Color.DangerSoft,
			},
		}, 3).Parent =
			body
	end
	if profile then
		local since = os.date("*t", profile.memberSince)
		strip({
			{ caption = "Member since", value = `{MONTHS[since.month]} {since.year}` },
			{ caption = "All-time chips", value = ProfileSchema.formatCount(profile.chipsEarned or 0) },
			{ caption = "Rooms created", value = tostring(profile.roomsCreated) },
			{ caption = "Rooms visited", value = tostring(profile.roomsVisited) },
		}, 4).Parent =
			body
	end
	if summary then
		local empty = summary.bio == ""
		block({
			Name = "Bio",
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 5,
			Children = {
				Style.padding(12, 14),
				Create("UISizeConstraint", { MinSize = Vector2.new(0, 60) }),
				Style.text(
					"Body",
					if not empty
						then summary.bio
						elseif isMe() then "You have no bio yet."
						else "This player has no bio yet.",
					{
						AutomaticSize = Enum.AutomaticSize.Y,
						Size = UDim2.fromScale(1, 0),
						TextWrapped = true,
						TextColor3 = if empty then Theme.Color.TextMuted else Theme.Color.Text,
					}
				),
			},
		}).Parent =
			body
	end
	if isMe() then
		if summary then
			wideButton("Edit bio", "secondary", nil, 6, function()
				show("bio")
			end).Instance.Parent =
				body
		end
		wideButton("Customize", "primary", "crown", 7, function()
			CustomizePanel.open()
		end).Instance.Parent =
			body
	elseif summary then
		wideButton("Leave a comment", "primary", "chat", 6, function()
			cameFrom = "profile"
			show("write")
		end).Instance.Parent =
			body
	end
	if summary and data.latest and not blockedUsers()[data.latest.by] then
		Panel.section("Newest comment", 8).Parent = body
		commentCard(data.latest, 9).Parent = body
	end
end

local function profilePage(body: Instance, quiet: boolean)
	local mine = token
	if not quiet then
		header(1).Parent = body
		for i = 2, 4 do
			Skeleton.new(UDim2.new(1, 0, 0, 60), Theme.Radius.Card, i).Parent = body
		end
	end
	local profile: any = nil
	local waiting = 2
	local thread = coroutine.running()
	local function done()
		waiting -= 1
		if waiting == 0 then
			task.spawn(thread)
		end
	end
	local target = shownUser
	local data: any = nil
	task.defer(function()
		data = ask("Board_Get", true, target)
		done()
	end)
	task.defer(function()
		local result = ask("Profile_Get", true, target)
		profile = result and result.profile
		done()
	end)
	coroutine.yield()
	if token == mine and (data or not quiet) then
		boardData = data
		drawProfile(body, profile)
	end
end

local function commentsPage(body: Instance, quiet: boolean)
	local mine = token
	local loaded = 0 -- pages shown
	local list = Create("Frame", {
		Name = "List",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Children = { Style.list(Enum.FillDirection.Vertical, GAP) },
	})
	local more = wideButton("Show more", "secondary", nil, 4, function() end)
	more.Instance.Visible = false
	local loading = false
	local function load(first: boolean)
		if loading then
			return
		end
		loading = true
		more:setLoading(true)
		local asked = sort
		local result = ask(
			"Board_Comments",
			false,
			{ userId = shownUser, sort = asked, page = if first then 1 else loaded + 1 }
		)
		loading = false
		if token ~= mine then
			return
		end
		more:setLoading(false)
		if asked ~= sort then
			load(true)
			return
		end
		if first then
			clear(list)
			loaded = 0
		end
		if not result then
			if first then
				note("The comments couldn't be loaded. Try again in a moment.", 1).Parent = list
			end
			return
		end
		local blocked = blockedUsers()
		for i, view in result.comments do
			if not blocked[view.by] then
				commentCard(view, loaded * BoardRules.PAGE_SIZE + i).Parent = list
			end
		end
		loaded += 1
		more.Instance.Visible = result.more
		if first and #result.comments == 0 then
			note(
				if isMe()
					then "Nobody has left you a comment yet."
					else `No comments yet. Be the first to leave {shownName} one.`,
				1
			).Parent =
				list
		end
	end
	more.Activated:Connect(function()
		load(false)
	end)
	if not quiet then
		for i = 1, 3 do
			Skeleton.new(UDim2.new(1, 0, 0, 110), Theme.Radius.Card, i).Parent = list
		end
	else
		-- Fetch first, then swap, so a live change doesn't flash.
		load(true)
		if token ~= mine then
			return
		end
	end
	clear(body)
	local tabs = Tabs.new({ { id = "new", label = "Newest" }, { id = "top", label = "Top" } }, sort, 2)
	tabs.Changed:Connect(function(id)
		sort = id
		load(true)
	end)
	if not isMe() then
		wideButton("Leave a comment", "primary", "chat", 1, function()
			cameFrom = "comments"
			show("write")
		end).Instance.Parent =
			body
	end
	tabs.Instance.Parent = body
	list.Parent = body
	more.Instance.Parent = body
	if not quiet then
		load(true)
	end
end

-- Counts the shared one-a-minute text limit down on a button.
local function countdown(seconds: number, tick: (number) -> ())
	local mine = token
	local ends = os.clock() + seconds
	task.spawn(function()
		while token == mine do
			local left = math.max(0, math.ceil(ends - os.clock()))
			tick(left)
			if left == 0 then
				return
			end
			task.wait(0.5)
		end
	end)
end

local function writePage(body: Instance)
	local mine = token
	local target = shownUser
	local draft = drafts[target] or { text = "", badge = BoardRules.BADGES[1].id }
	drafts[target] = draft
	local post: any
	local left, sending = 0, false

	local function refresh()
		local badge = BoardRules.badge(draft.badge) :: BoardRules.Badge
		local credits = localPlayer:GetAttribute("HR_Credits")
		local short = type(credits) == "number" and credits < badge.price
		local empty = BoardRules.tidy(draft.text) == "" and not draft.image
		post:setText(
			if left > 0
				then `You can write again in {left}s`
				elseif short then `Not enough Credits ({EconomyRules.format(badge.price)} needed)`
				else `Post for {EconomyRules.format(badge.price)} Credits`
		)
		post:setDisabled(left > 0 or short or empty or sending)
		keepOpen(not empty)
	end

	post = wideButton("", "primary", "credits", 7, function()
		if sending then
			return
		end
		sending = true
		refresh()
		post:setLoading(true)
		local result = ask("Board_Post", false, {
			userId = target,
			badge = draft.badge,
			text = BoardRules.tidy(draft.text),
			image = draft.image,
		})
		sending = false
		if result then
			if draft.image then
				PicturePicker.remember(draft.image)
			end
			drafts[target] = nil
			Toast.show("Comment posted", "success", 2)
			if token == mine then
				sort = "new"
				show("comments")
			end
		elseif token == mine then
			post:setLoading(false)
			refresh()
			-- A blocked word also uses up this minute's turn.
			local fresh = ask("Board_Get", true, target)
			if fresh and token == mine then
				countdown(fresh.wait, function(v)
					left = v
					refresh()
				end)
			end
		end
	end)

	local area = textArea(
		`Say something about {shownName}`,
		BoardRules.MAX_COMMENT,
		draft.text,
		function(text)
			draft.text = text
			refresh()
		end
	)
	area.LayoutOrder = 1
	area.Parent = body

	-- The picture: a button, which becomes the picker.
	local addPicture: any = nil
	local picker: any = nil
	local function openPicker()
		addPicture:setText("Remove picture")
		picker = PicturePicker.new(draft.image, 3)
		picker.Changed:Connect(function(id)
			draft.image = id
			refresh()
		end)
		picker.Instance.Parent = body
	end
	addPicture = wideButton("Add a picture", "secondary", nil, 2, function()
		if sending then
			return
		elseif picker then
			picker.Instance:Destroy()
			picker = nil
			draft.image = nil
			addPicture:setText("Add a picture")
			refresh()
		elseif PicturePicker.access() == "open" then
			openPicker()
		else
			ShopPanel.open("robux")
		end
	end)
	addPicture.Instance.Parent = body
	local function showPictures()
		addPicture.Instance.Visible = PicturePicker.access() ~= "none"
	end
	local stopWatching = PicturePicker.watchAccess(showPictures)
	addPicture.Instance.Destroying:Connect(stopWatching)
	showPictures()
	if PicturePicker.access() == "open" and draft.image then
		openPicker()
	else
		draft.image = nil
	end
	Panel.section("Pick a badge", 4).Parent = body

	local columns = 3
	local tileH = 116
	local rows = math.ceil(#BoardRules.BADGES / columns)
	local grid = Create("Frame", {
		Name = "Badges",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, rows * tileH + (rows - 1) * GAP),
		LayoutOrder = 5,
		Children = {
			Create("UIGridLayout", {
				CellSize = UDim2.new(1 / columns, -math.ceil(GAP * (columns - 1) / columns), 0, tileH),
				CellPadding = UDim2.fromOffset(GAP, GAP),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = body,
	})
	local rims: { [string]: UIStroke } = {}
	local function select(id: string)
		draft.badge = id
		for badgeId, rim in rims do
			rim.Color = if badgeId == id then Theme.Color.GoldBright else Theme.Color.Rim
			rim.Thickness = if badgeId == id then 3 else Theme.Size.RimWidth
		end
	end
	for i, badge in BoardRules.BADGES do
		local rim = Chunky.rim()
		rims[badge.id] = rim
		local tile = Create("TextButton", {
			Name = badge.id,
			Text = "",
			BackgroundColor3 = Theme.Color.Card,
			LayoutOrder = i,
			Children = {
				Style.corner(Theme.Radius.Card),
				rim,
				Style.list(
					Enum.FillDirection.Vertical,
					2,
					Enum.HorizontalAlignment.Center,
					Enum.VerticalAlignment.Center
				),
				Style.art(badge.art, 40, { LayoutOrder = 1 }),
				Style.text("BodyStrong", badge.name, { LayoutOrder = 2 }),
				Style.text("BodyStrong", `{BoardRules.signed(badge.karma)} karma`, {
					LayoutOrder = 3,
					TextColor3 = karmaColor(badge.karma),
				}),
				Style.text("Meta", `{EconomyRules.format(badge.price)} Credits`, { LayoutOrder = 4 }),
			},
			Parent = grid,
		})
		Interact.attach(tile, {
			hover = function(v)
				Motion.play(tile, "Hover", {
					BackgroundColor3 = if v then Theme.Color.CardHover else Theme.Color.Card,
				})
			end,
		})
		tile.Activated:Connect(function()
			select(badge.id)
			refresh()
		end)
	end
	select(draft.badge)

	local info = "You get one comment on each player's profile. Everyone can read it."
	if boardData and boardData.mine then
		info = "This replaces the comment you already left here, and its karma."
	end
	note(info, 6).Parent = body
	post.Instance.Parent = body
	local connection = localPlayer:GetAttributeChangedSignal("HR_Credits"):Connect(refresh)
	post.Instance.Destroying:Connect(function()
		connection:Disconnect()
	end)
	refresh()
	local fresh = ask("Board_Get", true, target)
	if fresh and token == mine then
		boardData = fresh
		if fresh.blocked then
			clear(body)
			keepOpen(false)
			note("This player isn't taking comments from you.", 1).Parent = body
			return
		end
		countdown(fresh.wait, function(v)
			left = v
			refresh()
		end)
	end
end

local function bioPage(body: Instance)
	local mine = token
	local start = if boardData then boardData.board.bio else ""
	local text = start
	local left, sending = 0, false
	local save: any
	local function refresh()
		local changed = BoardRules.tidy(text) ~= start
		-- Clearing it isn't new text, so it never has to wait.
		local waiting = left > 0 and BoardRules.tidy(text) ~= ""
		save:setText(if waiting then `You can write again in {left}s` else "Save bio")
		save:setDisabled(waiting or not changed or sending)
		keepOpen(changed)
	end
	save = wideButton("", "primary", nil, 3, function()
		if sending then
			return
		end
		sending = true
		refresh()
		save:setLoading(true)
		local result = ask("Board_SetBio", false, BoardRules.tidy(text))
		sending = false
		if token ~= mine then
			return
		end
		if result then
			Toast.show("Bio saved", "success", 2)
			show("profile")
			return
		end
		save:setLoading(false)
		refresh()
		local fresh = ask("Board_Get", true, shownUser)
		if fresh and token == mine then
			countdown(fresh.wait, function(v)
				left = v
				refresh()
			end)
		end
	end)
	local area = textArea("Tell people about yourself", BoardRules.MAX_BIO, start, function(value)
		text = value
		refresh()
	end)
	area.LayoutOrder = 1
	area.Parent = body
	note("Everyone can read your bio. Don't share personal details.", 2).Parent = body
	save.Instance.Parent = body
	refresh()
	countdown(if boardData then boardData.wait else 0, function(v)
		left = v
		refresh()
	end)
end

---------------------------------------------------------------- the panel

local TITLES: { [Page]: string } = {
	profile = "Profile",
	comments = "Comments",
	write = "Leave a comment",
	bio = "Edit bio",
}

local function draw(quiet: boolean)
	local p = panel
	if not p then
		return
	end
	token += 1
	local body = p.Body
	if not quiet then
		clear(body)
		body.CanvasPosition = Vector2.zero
		keepOpen(false)
		p:setTitle(TITLES[page], if page == "comments" or page == "write" then `For {shownName}` else nil)
	end
	task.spawn(function()
		if page == "profile" then
			profilePage(body, quiet)
		elseif page == "comments" then
			commentsPage(body, quiet)
		elseif page == "write" then
			writePage(body)
		else
			bioPage(body)
		end
	end)
end

show = function(next: Page)
	page = next
	draw(false)
end

local function getPanel(): Panel.Panel
	if panel then
		return panel
	end
	local p = Panel.new({
		title = "Profile",
		art = "nametag",
		width = WIDTH,
		maxHeight = 680,
		showBack = true,
	})
	p.Back:Connect(function()
		if page == "profile" then
			PanelHost.hide()
		elseif page == "write" then
			show(cameFrom)
		else
			show("profile")
		end
	end)
	NetClient.on("Board_Changed", function(userId: number)
		if userId == shownUser and PanelHost.current() == p and (page == "profile" or page == "comments") then
			draw(true)
		end
	end)
	PanelHost.Changed:Connect(function(open)
		if open ~= p then
			token += 1 -- stop countdowns and late answers
		end
	end)
	panel = p
	return p
end

local function openAt(userId: number, first: Page)
	local player = Players:GetPlayerByUserId(userId)
	if not player then
		Toast.show("That player has left.", "info", 2)
		return
	end
	if userId ~= shownUser then
		boardData = nil
	end
	shownUser = userId
	shownName = player.DisplayName
	cameFrom = "profile"
	PanelHost.show(getPanel())
	show(first)
end

function ProfilePanel.open(userId: number)
	openAt(userId, "profile")
end

function ProfilePanel.write(userId: number)
	openAt(userId, "write")
end

return ProfilePanel
