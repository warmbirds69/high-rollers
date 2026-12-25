--!nonstrict
-- Small player card that pops up next to a name or avatar: picture, karma, the main
-- action and how loud they sound to you. Clicking the top opens the full profile
-- (ProfilePanel). The host and mods also get Quick seat / Unseat here. The ••• button lists
-- everything else you can do, plus the host's and mods' controls for the room. Add friend, Block and View avatar use Roblox's own prompts;
-- reporting only exists in the Roblox menu, so that entry says where to find it.
--
-- One card at a time. It closes on a click outside it or on Esc.
-- Usage: ProfileCard.attach(guiObject, userId) makes any element open the card.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Button = require(script.Parent.Parent.Components.Button)
local Chip = require(script.Parent.Parent.Components.Chip)
local Slider = require(script.Parent.Parent.Components.Slider)
local Toast = require(script.Parent.Parent.Components.Toast)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)
local SeatPicker = require(script.Parent.SeatPicker)
local CustomizePanel = require(script.Parent.CustomizePanel)
local CosmeticStyle = require(script.Parent.Parent.Core.CosmeticStyle)
local CardDecks = require(ReplicatedStorage.Shared.Config.CardDecks)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Interact = require(script.Parent.Parent.Core.Interact)
local Motion = require(script.Parent.Parent.Core.Motion)
local KarmaPill = require(script.Parent.Parent.Components.KarmaPill)
local RoomCamera = require(script.Parent.Parent.Parent.Controllers.RoomCamera)
local PanelHost = require(script.Parent.PanelHost)
local ProfilePanel = require(script.Parent.ProfilePanel)
local RoomContext = require(script.Parent.Parent.Parent.Controllers.RoomContext)
local HostActions = require(ReplicatedStorage.Shared.Room.HostActions)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)

local ProfileCard = {}

local WIDTH = 300
local GAP = 8
local PHONE_TOP_ROW = 52 -- space the buttons along the top take on a phone

local current: Frame? = nil
local token = 0

local function hostUserId(): number
	local room = ReplicatedStorage:FindFirstChild("HR_Room")
	local id = room and room:GetAttribute("HostUserId")
	return if type(id) == "number" then id else 0
end

function ProfileCard.close()
	token += 1
	if current then
		current:Destroy()
		current = nil
	end
end

-- One line of the ••• menu. Returns the button and a function that renames it.
local function menuItem(
	icon: string,
	label: string,
	order: number,
	color: Color3?,
	run: () -> ()
): (TextButton, (string) -> ())
	local text = Style.text("BodyStrong", label, { LayoutOrder = 2, TextColor3 = color or Theme.Color.Text })
	local button: TextButton = Create("TextButton", {
		Name = label,
		Text = "",
		BackgroundColor3 = Theme.Color.CardHover,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, if Viewport.isPhone() then 30 else 34),
		LayoutOrder = order,
		Children = {
			Style.corner(8),
			Style.padding(0, 10),
			Style.list(
				Enum.FillDirection.Horizontal,
				10,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.icon(icon, 18, color or Theme.Color.Text, { LayoutOrder = 1 }),
			text,
		},
	})
	Interact.attach(button, {
		hover = function(v)
			Motion.play(button, "Hover", { BackgroundTransparency = if v then 0 else 1 })
		end,
	})
	button.Activated:Connect(function()
		local ok, err = pcall(run)
		if not ok then
			warn(`[HR:Profile] {label} failed: {err}`)
			Toast.show("That isn't available right now.", "error", 3)
		end
	end)
	return button, function(value: string)
		text.Text = value
	end
end

local function menuLine(order: number): Frame
	return Create("Frame", {
		Name = "Line",
		BackgroundColor3 = Theme.Color.Rim,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 2),
		LayoutOrder = order,
	})
end

-- Opens the card for userId next to `anchor` (a GuiObject on screen).
function ProfileCard.open(userId: number, anchor: GuiObject)
	ProfileCard.close()
	local myToken = token
	local container = Layers.popoverRootFor(anchor)
	if not container then
		return
	end
	local localPlayer = Players.LocalPlayer
	local target = Players:GetPlayerByUserId(userId)
	local isMe = userId == localPlayer.UserId
	local isHost = userId ~= 0 and userId == hostUserId()
	local amHost = hostUserId() == localPlayer.UserId
	local inRoom = ReplicatedStorage:FindFirstChild("HR_Room") ~= nil
	-- Host and mod tools for this player (the server checks again).
	local canManage = inRoom
		and target ~= nil
		and not isMe
		and not isHost
		and RoomContext.isStaff(localPlayer)

	local busy = false
	local function ask(remote: string, request: any, after: (() -> ())?)
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			local ok, result = pcall(NetClient.invoke, remote, request)
			busy = false
			if token ~= myToken then
				return
			end
			if ok and type(result) == "table" and result.ok then
				if after then
					after()
				end
			else
				local message = if ok
						and type(result) == "table"
						and type(result.message) == "string"
					then result.message
					else "That didn't work. Try again in a moment."
				Toast.show(message, "error", 3)
			end
		end)
	end

	local function run(actionName: string, after: (() -> ())?)
		ask("Host_Action", { action = actionName, userId = userId }, after)
	end

	local holder: Frame = Create("Frame", {
		Name = "ProfileCard",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Parent = container,
	})
	current = holder
	local catcher: TextButton = Create("TextButton", {
		Name = "Catcher",
		Text = "",
		BackgroundTransparency = 1,
		-- Bigger than its layer, which leaves out the sides of a phone.
		Position = UDim2.fromOffset(-200, -200),
		Size = UDim2.new(1, 400, 1, 400),
		Selectable = false,
		Parent = holder,
	})
	catcher.Activated:Connect(ProfileCard.close)

	---------------------------------------------------------------- header
	local function openProfile()
		ProfileCard.close()
		ProfilePanel.open(userId)
	end

	-- ••• (only on someone else's card)
	local dots: TextButton? = nil
	if target and not isMe then
		local button: TextButton = Create("TextButton", {
			Name = "More",
			Text = "",
			BackgroundColor3 = Theme.Color.ButtonDark,
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromOffset(38, 34),
			ZIndex = 4,
			Children = { Style.corner(Theme.Radius.Control) },
		})
		Chunky.dress(button)
		for i = -1, 1 do
			Create("Frame", {
				Name = "Dot",
				BackgroundColor3 = Theme.Color.Text,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0.5, i * 8, 0.5, -1),
				Size = UDim2.fromOffset(5, 5),
				Children = { Style.corner(Theme.Radius.Pill) },
				Parent = button,
			})
		end
		Interact.attach(button, {
			hover = function(v)
				Motion.play(button, "Hover", {
					BackgroundColor3 = if v
						then Theme.Color.ButtonDark:Lerp(Color3.new(1, 1, 1), 0.12)
						else Theme.Color.ButtonDark,
				})
			end,
		})
		dots = button
	end

	-- What doesn't fit beside the picture goes on a second line, never past the card's edge.
	local function wrapped(gap: number): UIListLayout
		local layout = Style.list(Enum.FillDirection.Horizontal, gap)
		layout.Wraps = true
		layout.ItemLineAlignment = Enum.ItemLineAlignment.Center
		return layout
	end

	local tags: Frame = Create("Frame", {
		Name = "Tags",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Children = {
			wrapped(6),
			KarmaPill.new({ userId = userId, layoutOrder = 0 }),
			if target and target:GetAttribute("HR_VIP") == true
				then Chip.new({ text = "VIP", tone = "gold", icon = "star", layoutOrder = 1 }).Instance
				else nil,
			if isHost
				then Chip.new({ text = "Host", tone = "gold", icon = "crown", layoutOrder = 1 }).Instance
				elseif target and inRoom and RoomContext.isMod(target) then Chip.new({
					text = "Mod",
					tone = "blue",
					icon = "shield",
					layoutOrder = 1,
				}).Instance
				else nil,
		},
	})
	-- Already friends: a small tag beside the karma.
	local friendsTag = Chip.new({ text = "Friends", tone = "purple", layoutOrder = 3 }).Instance
	friendsTag.Visible = false
	friendsTag.Parent = tags

	-- Equipped title, beside the @name (hidden for "No title").
	local titleLabel = Style.text("BodyStrong", "", { LayoutOrder = 2, Visible = false })
	local stopTitle = CosmeticStyle.watch(userId, "title", function(item)
		titleLabel.Visible = item.id ~= Cosmetics.DEFAULT.title
		titleLabel.Text = item.name
		CosmeticStyle.paint(titleLabel, item)
	end)
	holder.Destroying:Connect(stopTitle)

	local header: Frame = Create("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH - 32, 64),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Children = {
			Avatar.new({
				userId = userId,
				size = 64,
				frame = true,
			}).Instance,
			Create("Frame", {
				Name = "Names",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(76, 0),
				Size = UDim2.new(1, -76, 0, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				Children = {
					Style.list(Enum.FillDirection.Vertical, 3),
					Style.text("Heading", if target then target.DisplayName else "Player", {
						LayoutOrder = 1,
						AutomaticSize = Enum.AutomaticSize.None,
						Size = UDim2.new(1, if isMe then 0 else -44, 0, 24),
						TextTruncate = Enum.TextTruncate.AtEnd,
					}),
					Create("Frame", {
						Name = "Handle",
						BackgroundTransparency = 1,
						Size = UDim2.fromScale(1, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						LayoutOrder = 2,
						Children = {
							wrapped(8),
							Style.text("Meta", if target then `@{target.Name}` else "", { LayoutOrder = 1 }),
							titleLabel,
						},
					}),
					tags,
					Style.text("Meta", "Click to view profile", { LayoutOrder = 4 }),
				},
			}),
			Create("TextButton", {
				Name = "ViewProfile",
				Text = "",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 3,
				Events = { Activated = openProfile },
			}),
			dots,
		},
	})

	---------------------------------------------------------------- main action
	local comment: Frame? = nil
	if target and not isMe then
		local button = Button.new({
			text = "Leave a comment",
			variant = "primary",
			art = "chat",
			width = UDim.new(1, 0),
		})
		button.Activated:Connect(function()
			ProfileCard.close()
			ProfilePanel.write(userId)
		end)
		comment = Create("Frame", {
			Name = "Comment",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH - 32, Theme.Size.ControlHeight),
			LayoutOrder = 4,
			Children = { button.Instance },
		})
	end

	---------------------------------------------------------------- voice: mute for me
	local openPicker: () -> ()
	local voiceRow: Frame? = nil
	if target and not isMe and VoiceController.canMuteLocally(userId) then
		-- How loud they sound to you (like the reference's volume slider).
		local percent = Style.text("Meta", "", {
			LayoutOrder = 3,
			AutomaticSize = Enum.AutomaticSize.None,
			Size = UDim2.fromOffset(44, 24),
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		local speaker = Style.icon("volume-2", 20, Theme.Color.TextMuted, { LayoutOrder = 1 })
		local slider =
			Slider.new({ value = VoiceController.volume(userId), width = UDim.new(1, -82), layoutOrder = 2 })
		local function label(v: number)
			percent.Text = `{math.floor(v * 100 + 0.5)}%`
			speaker.ImageColor3 = if v <= 0 then Theme.Color.DangerSoft else Theme.Color.TextMuted
		end
		label(slider:get())
		slider.Changed:Connect(function(v)
			VoiceController.setVolume(userId, v)
			label(v)
		end)
		voiceRow = Create("Frame", {
			Name = "Voice",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH - 32, 28),
			LayoutOrder = 5,
			Children = {
				Style.list(
					Enum.FillDirection.Horizontal,
					10,
					Enum.HorizontalAlignment.Left,
					Enum.VerticalAlignment.Center
				),
				speaker,
				slider.Instance,
				percent,
			},
		})
	end

	-- Seat picker (yourself, or the host moving someone). Back returns to an open panel.
	openPicker = function()
		SeatPicker.backTo = PanelHost.current()
		ProfileCard.close()
		SeatPicker.open(userId)
	end

	-- Seat or unseat this player, whichever fits where they are now.
	local manageSeat: Frame? = nil
	if canManage and target then
		local quick = Button.new({
			text = "Quick seat",
			variant = "primary",
			art = "seat",
			width = UDim.new(1, 0),
		})
		quick.Activated:Connect(function()
			run("moveSeat", ProfileCard.close)
		end)
		local unseat = Button.new({
			text = "Unseat",
			variant = "danger",
			art = "players",
			width = UDim.new(1, 0),
		})
		unseat.Activated:Connect(function()
			run("toAudience", ProfileCard.close)
		end)
		local function showSeat()
			local spot = Seating.decode(tostring(target:GetAttribute("HR_Spot") or ""))
			local atTable = spot ~= nil and spot.kind == "table"
			quick.Instance.Visible = not atTable
			unseat.Instance.Visible = atTable
		end
		showSeat()
		local conn = target:GetAttributeChangedSignal("HR_Spot"):Connect(showSeat)
		holder.Destroying:Connect(function()
			conn:Disconnect()
		end)
		manageSeat = Create("Frame", {
			Name = "ManageSeat",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH - 32, Theme.Size.ControlHeight),
			LayoutOrder = 3,
			Children = { quick.Instance, unseat.Instance },
		})
	end

	local selfSeat: Frame? = nil
	if isMe and inRoom and RoomContext.isStaff(localPlayer) then
		local change = Button.new({
			text = "Change seat",
			variant = "secondary",
			art = "seat",
			width = UDim.new(1, 0),
		})
		change.Activated:Connect(openPicker)
		selfSeat = Create("Frame", {
			Name = "ChangeSeat",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH - 32, Theme.Size.ControlHeight),
			LayoutOrder = 5,
			Children = { change.Instance },
		})
	end

	-- Your own card: pick your speaking border, frame and title.
	local customize: Frame? = nil
	if isMe then
		local button = Button.new({
			text = "Customize",
			variant = "primary",
			art = "crown",
			width = UDim.new(1, 0),
		})
		button.Activated:Connect(function()
			ProfileCard.close()
			CustomizePanel.open()
		end)
		customize = Create("Frame", {
			Name = "Customize",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH - 32, Theme.Size.ControlHeight),
			LayoutOrder = 5,
			Children = { button.Instance },
		})
	end

	---------------------------------------------------------------- ••• menu
	local menu: Frame? = nil
	if target and dots then
		local list: Frame = Create("Frame", {
			Name = "Menu",
			Active = true,
			BackgroundColor3 = Theme.Color.CardRaised,
			Size = UDim2.fromOffset(190, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			ZIndex = 10,
			Visible = false,
			Children = {
				Style.corner(Theme.Radius.Card),
				Chunky.outline(),
				Chunky.rim(),
				Style.padding(6, 6),
				Style.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Left),
			},
		})
		menu = list
		local function add(icon: string, label: string, order: number, color: Color3?, run: () -> ())
			local button, rename = menuItem(icon, label, order, color, run)
			button.Parent = list
			return button, rename
		end

		local addFriend = add("plus", "Add friend", 1, nil, function()
			StarterGui:SetCore("PromptSendFriendRequest", target)
			ProfileCard.close()
		end)
		addFriend.Visible = false
		task.spawn(function()
			local ok, friends = pcall(localPlayer.IsFriendsWith, localPlayer, userId)
			if token == myToken then
				addFriend.Visible = not (ok and friends)
				friendsTag.Visible = ok and friends == true
			end
		end)
		add("user", "View profile", 2, nil, openProfile)
		add("smile", "View avatar", 3, nil, function()
			GuiService:InspectPlayerFromUserId(userId)
			ProfileCard.close()
		end)
		if inRoom then
			local pinned = RoomCamera.pinned() == userId
			add("eye", if pinned then "Unpin camera" else "Pin camera", 4, nil, function()
				RoomCamera.pin(if pinned then nil else userId)
				if not pinned then
					Toast.show(`Camera pinned on {target.DisplayName}. Unpin it in the same menu.`, "info", 4)
				end
				ProfileCard.close()
			end)
		end
		menuLine(5).Parent = list
		add("x", "Block", 6, Theme.Color.DangerSoft, function()
			StarterGui:SetCore("PromptBlockPlayer", target)
			ProfileCard.close()
		end)
		add("triangle-alert", "Report player", 7, Theme.Color.DangerSoft, function()
			ProfileCard.close()
			Toast.show(
				`To report @{target.Name}, open the Roblox menu (top left) and pick Report.`,
				"info",
				7
			)
		end)

		-- Host and mod controls
		if canManage then
			menuLine(8).Parent = list
			Style.text("Label", if amHost then "HOST CONTROLS" else "MOD CONTROLS", {
				LayoutOrder = 9,
				TextColor3 = Theme.Color.Gold,
				AutomaticSize = Enum.AutomaticSize.None,
				Size = UDim2.new(1, 0, 0, 20),
				Children = { Style.padding(0, 10) },
				Parent = list,
			})
			local function on(name: string): boolean
				return target:GetAttribute(name) == true
			end
			local _, chat = add("message-circle", "Mute chat", 10, nil, function()
				run(if on("HR_ChatMuted") then "chatUnmute" else "chatMute")
			end)
			local _, voice = add("mic-off", "Mute voice", 11, nil, function()
				run(if on("HR_VoiceMuted") then "voiceUnmute" else "voiceMute")
			end)
			add("armchair", "Change seat", 12, nil, function()
				openPicker()
			end)
			local modItem, mod = add("shield", "Make mod", 13, nil, function()
				run(if on("HR_Mod") then "modRemove" else "modAdd")
			end)
			local function refresh()
				chat(if on("HR_ChatMuted") then "Unmute chat" else "Mute chat")
				voice(if on("HR_VoiceMuted") then "Unmute voice" else "Mute voice")
				mod(if on("HR_Mod") then "Remove mod" else "Make mod")
			end
			modItem.Visible = amHost or not HostActions.isHostOnly("modAdd")
			if amHost and CardDecks.pictureOf(userId) then
				add("eye", "Remove card picture", 13, nil, function()
					ask("Deck_RemovePicture", userId, ProfileCard.close)
				end)
			end
			-- Out of the room: a second tap within a few seconds does it.
			local function outOfRoom(icon: string, label: string, order: number, action: string)
				local confirming = false
				local item, rename
				item, rename = add(icon, label, order, Theme.Color.DangerSoft, function()
					if confirming then
						run(action, ProfileCard.close)
						return
					end
					confirming = true
					rename(`Tap to {string.lower(label)}`)
					task.delay(3, function()
						confirming = false
						if token == myToken then
							rename(label)
						end
					end)
				end)
				item.Visible = amHost or not HostActions.isHostOnly(action)
			end
			outOfRoom("door-open", "Kick", 14, "kick") -- they can come back
			outOfRoom("lock", "Ban", 15, "ban") -- not until the room closes
			refresh()
			for _, name in { "HR_ChatMuted", "HR_VoiceMuted", "HR_Mod" } do
				local conn = target:GetAttributeChangedSignal(name):Connect(refresh)
				holder.Destroying:Connect(function()
					conn:Disconnect()
				end)
			end
		end
	end

	local card: Frame = Create("Frame", {
		Name = "Card",
		BackgroundColor3 = Theme.Color.Panel,
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Active = true,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Chunky.outline(),
			Chunky.rim(Theme.Color.Gold),
			Style.padding(16, 16, 16, 16),
			Style.list(Enum.FillDirection.Vertical, 12, Enum.HorizontalAlignment.Left),
			header,
			manageSeat,
			comment,
			voiceRow,
			customize,
			selfSeat,
		},
		Parent = holder,
	})
	local scale = Layers.applyScale(card, nil, function(screen)
		return screen - Vector2.new(GAP * 2, GAP * 2)
	end)

	-- Place it beside the anchor, kept fully on screen.
	local function place()
		local s = scale.Scale
		local size = card.AbsoluteSize
		local bounds = container.AbsoluteSize
		local from = Layers.positionIn(container, anchor)
		local x
		if anchor.Name == "ProfilePoint" then
			-- Clicked in the room: beside the player, like the reference.
			x = from.X
			if x + size.X > bounds.X - GAP then
				x = from.X - size.X - 48 * s
			end
		else
			x = from.X - size.X - GAP * s -- left of the anchor (chat is on the right)
			if x < GAP then
				x = from.X + anchor.AbsoluteSize.X + GAP * s
			end
		end
		local y = from.Y
		x = math.clamp(x, GAP, math.max(GAP, bounds.X - size.X - GAP))
		y = math.clamp(y, GAP, math.max(GAP, bounds.Y - size.Y - GAP))
		card.Position = UDim2.fromOffset(x, y)
	end
	card:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	place()

	-- The menu opens under the ••• button, kept fully on screen.
	local list = menu
	local button = dots
	if list and button then
		list.Parent = holder
		-- On a phone the host's longer menu would reach under the buttons along the top.
		local top = if Viewport.isPhone() then PHONE_TOP_ROW else GAP
		Layers.applyScale(list, nil, function(screen)
			return screen - Vector2.new(GAP * 2, GAP + top)
		end)
		local function placeMenu()
			local size = list.AbsoluteSize
			local bounds = container.AbsoluteSize
			local from = Layers.positionIn(container, button)
			local x = from.X + button.AbsoluteSize.X - size.X
			local y = from.Y + button.AbsoluteSize.Y + 6
			list.Position = UDim2.fromOffset(
				math.clamp(x, GAP, math.max(GAP, bounds.X - size.X - GAP)),
				math.clamp(y, top, math.max(top, bounds.Y - size.Y - GAP))
			)
		end
		list:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeMenu)
		button:GetPropertyChangedSignal("AbsolutePosition"):Connect(placeMenu)
		button.Activated:Connect(function()
			list.Visible = not list.Visible
			placeMenu()
		end)
	end
end

-- Opens the card at a screen point (clicking a player in the 3D room).
local pointAnchor: Frame? = nil
function ProfileCard.openAt(userId: number, screen: Vector2)
	local anchor = pointAnchor
	if not anchor or not anchor.Parent then
		anchor = Create("Frame", {
			Name = "ProfilePoint",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(1, 1),
			Parent = Layers.get().Panels,
		})
		pointAnchor = anchor
	end
	(anchor :: Frame).Position = UDim2.fromOffset(screen.X + 24, screen.Y - 40)
	ProfileCard.open(userId, anchor :: Frame)
end

-- Makes `object` open the card for userId when clicked or tapped.
function ProfileCard.attach(object: GuiObject, userId: number)
	if userId == 0 then
		return
	end
	local hit: TextButton = Create("TextButton", {
		Name = "ProfileHit",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = object.ZIndex + 2,
		Parent = object,
	})
	hit.Activated:Connect(function()
		ProfileCard.open(userId, object)
	end)
end

UserInputService.InputBegan:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Escape and current then
		ProfileCard.close()
	end
end)

return ProfileCard
