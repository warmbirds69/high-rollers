--!nonstrict
-- Profile card that pops up next to a name or avatar (the references' profile popover).
-- Shows the player's saved stats from their profile (Profile_Get) and Roblox's own
-- social actions: Add friend and Block use Roblox's prompts, View avatar opens Roblox's
-- avatar inspect menu. Reporting stays in the Roblox menu (Esc > Report).
--
-- One card at a time. It closes on a click outside it, on Esc, or with the x.
-- Usage: ProfileCard.attach(guiObject, userId) makes any element open the card.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local EconomyRules = require(ReplicatedStorage.Shared.Economy.EconomyRules)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Button = require(script.Parent.Parent.Components.Button)
local Chip = require(script.Parent.Parent.Components.Chip)
local IconButton = require(script.Parent.Parent.Components.IconButton)
local Skeleton = require(script.Parent.Parent.Components.Skeleton)
local Slider = require(script.Parent.Parent.Components.Slider)
local Toast = require(script.Parent.Parent.Components.Toast)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)
local SeatPicker = require(script.Parent.SeatPicker)
local CustomizePanel = require(script.Parent.CustomizePanel)
local CosmeticStyle = require(script.Parent.Parent.Core.CosmeticStyle)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local PanelHost = require(script.Parent.PanelHost)

local ProfileCard = {}

local WIDTH = 300
local GAP = 8

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local current: Frame? = nil
local token = 0

local function hostUserId(): number
	local room = ReplicatedStorage:FindFirstChild("HR_Room")
	local id = room and room:GetAttribute("HostUserId")
	return if type(id) == "number" then id else 0
end

local function monthYear(timestamp: number): string
	local date = os.date("*t", timestamp)
	return `{MONTHS[date.month]} {date.year}`
end

function ProfileCard.close()
	token += 1
	if current then
		current:Destroy()
		current = nil
	end
end

-- A bright band that sweeps along an XP bar fill, over and over.
local function addShine(fill: Frame)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(1, Color3.new(1, 1, 1)),
	})
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.4, 1),
		NumberSequenceKeypoint.new(0.5, 0.35),
		NumberSequenceKeypoint.new(0.6, 1),
		NumberSequenceKeypoint.new(1, 1),
	})
	local overlay = Instance.new("Frame")
	overlay.Name = "Shine"
	overlay.BackgroundColor3 = Color3.new(1, 1, 1)
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.ZIndex = fill.ZIndex + 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = overlay
	gradient.Parent = overlay
	overlay.Parent = fill
	gradient.Offset = Vector2.new(-1, 0)
	TweenService:Create(
		gradient,
		TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 0.6),
		{ Offset = Vector2.new(1, 0) }
	):Play()
end

local function statCell(label: string, order: number): (Frame, (string?) -> ())
	local holder: Frame = Create("Frame", {
		Name = label,
		BackgroundColor3 = Theme.Color.Card,
		LayoutOrder = order,
		Children = {
			Style.corner(Theme.Radius.Control),
			Style.padding(8, 10, 8, 10),
			Style.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Left),
			Style.text("Label", string.upper(label), { LayoutOrder = 1 }),
		},
	})
	local value = Skeleton.new(UDim2.fromOffset(70, 16), 4, 2)
	value.Parent = holder
	local function set(text: string?)
		value:Destroy()
		value = Style.text("BodyStrong", text or "–", { LayoutOrder = 2 })
		value.Parent = holder
	end
	return holder, set
end

local function action(label: string, variant: string, order: number, width: UDim, run: () -> ()): any
	local button = Button.new({ text = label, variant = variant, layoutOrder = order, width = width })
	button.Activated:Connect(function()
		local ok, err = pcall(run)
		if not ok then
			warn(`[HR:Profile] {label} failed: {err}`)
			Toast.show("That isn't available right now.", "error", 3)
		end
	end)
	return button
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
	local closeButton = IconButton.new({
		icon = "x",
		art = "close",
		accessibleName = "Close",
		variant = "danger",
		size = 34,
	})
	closeButton.Instance.AnchorPoint = Vector2.new(1, 0)
	closeButton.Instance.Position = UDim2.new(1, 0, 0, 0)
	closeButton.Activated:Connect(ProfileCard.close)

	local tags: Frame = Create("Frame", {
		Name = "Tags",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 3,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			if isHost
				then Chip.new({ text = "Host", tone = "gold", icon = "crown", layoutOrder = 1 }).Instance
				else nil,
			if isMe then Chip.new({ text = "You", tone = "purple", layoutOrder = 2 }).Instance else nil,
		},
	})
	tags.Visible = isHost or isMe

	-- Equipped title, beside the @name (hidden for "No title").
	local titleLabel = Style.text("BodyStrong", "", { LayoutOrder = 2, Visible = false })
	local stopTitle = CosmeticStyle.watch(userId, "title", function(item)
		titleLabel.Visible = item.id ~= Cosmetics.DEFAULT.title
		titleLabel.Text = `·  {item.name}`
		CosmeticStyle.paint(titleLabel, item)
	end)
	holder.Destroying:Connect(stopTitle)

	local header: Frame = Create("Frame", {
		Name = "Header",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH - 32, 64),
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
				Size = UDim2.new(1, -76 - 28, 1, 0),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						2,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					Style.text("Heading", if target then target.DisplayName else "Player", {
						LayoutOrder = 1,
						AutomaticSize = Enum.AutomaticSize.None,
						Size = UDim2.new(1, 0, 0, 24),
						TextTruncate = Enum.TextTruncate.AtEnd,
					}),
					Create("Frame", {
						Name = "Handle",
						BackgroundTransparency = 1,
						Size = UDim2.fromOffset(0, 16),
						AutomaticSize = Enum.AutomaticSize.X,
						LayoutOrder = 2,
						Children = {
							Style.list(
								Enum.FillDirection.Horizontal,
								6,
								Enum.HorizontalAlignment.Left,
								Enum.VerticalAlignment.Center
							),
							Style.text("Meta", if target then `@{target.Name}` else "", { LayoutOrder = 1 }),
							titleLabel,
						},
					}),
					tags,
				},
			}),
			closeButton.Instance,
		},
	})

	---------------------------------------------------------------- stats
	local cellW = (WIDTH - 32 - 8) / 2
	local since, setSince = statCell("Member since", 1)
	local played, setPlayed = statCell("All-time chips", 2)
	local created, setCreated = statCell("Rooms created", 3)
	local visited, setVisited = statCell("Rooms visited", 4)
	-- Career rank: full-width card in the same style as the stats, with an XP line.
	local rankName = Style.text("BodyStrong", "–", { LayoutOrder = 2 })
	local levelValue = Style.text("BodyStrong", "–", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, 0, 0, 18),
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local xpFill: Frame = Create("Frame", {
		Name = "Fill",
		BackgroundColor3 = Theme.Color.Purple,
		Size = UDim2.fromScale(0, 1),
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	addShine(xpFill)
	local rankCard: Frame = Create("Frame", {
		Name = "Rank",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(WIDTH - 32, 58),
		LayoutOrder = 1,
		Children = {
			Style.corner(Theme.Radius.Control),
			Create("Frame", {
				Name = "Left",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Children = {
					Style.padding(8, 10, 8, 10),
					Style.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Left),
					Style.text("Label", "RANK", { LayoutOrder = 1 }),
					rankName,
				},
			}),
			Create("Frame", {
				Name = "Right",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Children = {
					Style.padding(8, 10, 8, 10),
					Style.text("Label", "LEVEL", {
						AnchorPoint = Vector2.new(1, 0),
						Position = UDim2.fromScale(1, 0),
						TextXAlignment = Enum.TextXAlignment.Right,
					}),
					levelValue,
				},
			}),
			Create("Frame", {
				Name = "Xp",
				BackgroundColor3 = Theme.Color.Base,
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -5),
				Size = UDim2.new(1, -20, 0, 3),
				Children = { Style.corner(Theme.Radius.Pill), xpFill },
			}),
		},
	})
	local function showRank()
		local xp = if target then target:GetAttribute("HR_XP") else nil
		local prestige = if target then target:GetAttribute("HR_Prestige") else nil
		if type(xp) ~= "number" then
			return
		end
		local level, into, need = EconomyRules.levelOf(xp)
		local rank = EconomyRules.rankOf(level)
		rankName.Text = rank.name
		rankName.TextColor3 = Color3.fromHex(rank.color)
		levelValue.Text = if type(prestige) == "number" and prestige > 0
			then `{level}  ·  {prestige} Prestige`
			else tostring(level)
		xpFill.Size = UDim2.fromScale(math.clamp(into / need, 0, 1), 1)
	end
	if target then
		local a = target:GetAttributeChangedSignal("HR_XP"):Connect(showRank)
		local b = target:GetAttributeChangedSignal("HR_Prestige"):Connect(showRank)
		holder.Destroying:Connect(function()
			a:Disconnect()
			b:Disconnect()
		end)
	end
	showRank()

	local stats: Frame = Create("Frame", {
		Name = "Stats",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH - 32, 58 + 8 + 2 * 58 + 8),
		LayoutOrder = 2,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Left),
			rankCard,
			Create("Frame", {
				Name = "Grid",
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(WIDTH - 32, 2 * 58 + 8),
				LayoutOrder = 2,
				Children = {
					Create("UIGridLayout", {
						CellSize = UDim2.fromOffset(cellW, 58),
						CellPadding = UDim2.fromOffset(8, 8),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					since,
					played,
					created,
					visited,
				},
			}),
		},
	})
	local notice = Style.text("Meta", "", {
		Name = "Notice",
		LayoutOrder = 3,
		Visible = false,
		Size = UDim2.fromOffset(WIDTH - 32, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
	})

	---------------------------------------------------------------- actions (Roblox's own prompts)
	local actions: Frame = Create("Frame", {
		Name = "Actions",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(WIDTH - 32, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 4,
		Visible = not isMe and target ~= nil,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center),
		},
	})
	if target and not isMe then
		local half = UDim.new(0.5, -4)
		local row: Frame = Create("Frame", {
			Name = "Main",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, Theme.Size.ControlHeight),
			LayoutOrder = 1,
			Children = {
				Style.list(
					Enum.FillDirection.Horizontal,
					8,
					Enum.HorizontalAlignment.Left,
					Enum.VerticalAlignment.Center
				),
			},
			Parent = actions,
		})
		local addFriend = action("Add friend", "primary", 1, half, function()
			StarterGui:SetCore("PromptSendFriendRequest", target)
		end)
		addFriend.Instance.Visible = false
		addFriend.Instance.Parent = row
		local friendsChip = Chip.new({ text = "Friends", tone = "purple", icon = "users", layoutOrder = 1 })
		friendsChip.Instance.Visible = false
		friendsChip.Instance.Parent = row
		task.spawn(function()
			local ok, friends = pcall(localPlayer.IsFriendsWith, localPlayer, userId)
			if token ~= myToken then
				return
			end
			addFriend.Instance.Visible = not (ok and friends)
			friendsChip.Instance.Visible = ok and friends == true
		end)
		action("View avatar", "secondary", 2, half, function()
			GuiService:InspectPlayerFromUserId(userId)
			ProfileCard.close()
		end).Instance.Parent =
			row
		action("Block", "ghost", 2, UDim.new(1, 0), function()
			StarterGui:SetCore("PromptBlockPlayer", target)
			ProfileCard.close()
		end).Instance.Parent =
			actions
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

	local selfSeat: Frame? = nil
	if isMe and ReplicatedStorage:FindFirstChild("HR_Room") and hostUserId() == localPlayer.UserId then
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

	---------------------------------------------------------------- host controls (room host only)
	local hostTools: Frame? = nil
	local inRoom = ReplicatedStorage:FindFirstChild("HR_Room") ~= nil
	if target and inRoom and not isMe and not isHost and hostUserId() == localPlayer.UserId then
		local half = UDim.new(0.5, -4)
		local grid: Frame = Create("Frame", {
			Name = "Grid",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH - 32, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 2,
			Children = {
				Create("UIGridLayout", {
					CellSize = UDim2.new(half, UDim.new(0, Theme.Size.ControlHeight)),
					CellPadding = UDim2.fromOffset(8, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
		})
		local busy = false
		local function run(actionName: string, after: (() -> ())?)
			if busy then
				return
			end
			busy = true
			task.spawn(function()
				local ok, result =
					pcall(NetClient.invoke, "Host_Action", { action = actionName, userId = userId })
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

		local chat = Button.new({
			text = "",
			variant = "secondary",
			art = "chat",
			layoutOrder = 1,
			width = half,
		})
		local voice =
			Button.new({ text = "", variant = "secondary", icon = "mic-off", layoutOrder = 2, width = half })
		local audience = Button.new({
			text = "Change seat",
			variant = "secondary",
			art = "seat",
			layoutOrder = 3,
			width = half,
		})
		local remove = Button.new({
			text = "Remove",
			variant = "danger",
			art = "leave",
			layoutOrder = 5,
			width = half,
		})
		-- Mods can pick the table's game, like the host.
		local mod = Button.new({
			text = "",
			variant = "secondary",
			art = "star",
			layoutOrder = 4,
			width = half,
		})
		for _, b in { chat, voice, audience, mod, remove } do
			b.Instance.Parent = grid
		end

		local confirming = false
		local function refresh()
			chat:setText(if target:GetAttribute("HR_ChatMuted") == true then "Unmute chat" else "Mute chat")
			voice:setText(
				if target:GetAttribute("HR_VoiceMuted") == true then "Unmute voice" else "Mute voice"
			)
			mod:setText(if target:GetAttribute("HR_Mod") == true then "Remove mod" else "Make mod")
			remove:setText(if confirming then "Tap to confirm" else "Remove")
		end
		refresh()
		for _, name in { "HR_ChatMuted", "HR_VoiceMuted", "HR_Mod", "HR_Spot" } do
			local conn = target:GetAttributeChangedSignal(name):Connect(refresh)
			holder.Destroying:Connect(function()
				conn:Disconnect()
			end)
		end

		chat.Activated:Connect(function()
			run(if target:GetAttribute("HR_ChatMuted") == true then "chatUnmute" else "chatMute")
		end)
		voice.Activated:Connect(function()
			run(if target:GetAttribute("HR_VoiceMuted") == true then "voiceUnmute" else "voiceMute")
		end)
		mod.Activated:Connect(function()
			run(if target:GetAttribute("HR_Mod") == true then "modRemove" else "modAdd")
		end)
		audience.Activated:Connect(function()
			openPicker()
		end)
		remove.Activated:Connect(function()
			if not confirming then
				confirming = true
				refresh()
				task.delay(3, function()
					confirming = false
					if token == myToken then
						refresh()
					end
				end)
				return
			end
			run("remove", ProfileCard.close)
		end)

		hostTools = Create("Frame", {
			Name = "HostTools",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(WIDTH - 32, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 6,
			Children = {
				Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Left),
				Style.text("Label", "HOST CONTROLS", { LayoutOrder = 1, TextColor3 = Theme.Color.Gold }),
				grid,
			},
		})
	end

	local reportHint = if target and not isMe
		then Style.text("Meta", "To report someone, use the Roblox menu (Esc > Report).", {
			Name = "ReportHint",
			LayoutOrder = 7,
			Size = UDim2.fromOffset(WIDTH - 32, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			TextWrapped = true,
		})
		else nil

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
			stats,
			notice,
			actions,
			voiceRow,
			customize,
			selfSeat,
			hostTools,
			reportHint,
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

	---------------------------------------------------------------- data
	task.spawn(function()
		local ok, result = pcall(NetClient.invoke, "Profile_Get", userId)
		if token ~= myToken then
			return
		end
		if ok and type(result) == "table" and result.ok and type(result.profile) == "table" then
			local p = result.profile
			setSince(monthYear(p.memberSince))
			setPlayed(ProfileSchema.formatCount(p.chipsEarned or 0))
			setCreated(tostring(p.roomsCreated))
			setVisited(tostring(p.roomsVisited))
		else
			for _, set in { setSince, setPlayed, setCreated, setVisited } do
				set(nil)
			end
			notice.Text = if ok
					and type(result) == "table"
					and type(result.message) == "string"
				then result.message
				else "Couldn't load this profile. Try again in a moment."
			notice.Visible = true
		end
	end)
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
