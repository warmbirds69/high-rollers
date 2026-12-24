--!nonstrict
-- Called Bluff on your screen while a match runs:
--   * your hand: a big fan of real cards at the bottom. Cards lift when you hover,
--     sway a little, and you can drag them into any order, or Sort them
--     (order is only on your screen; the server doesn't care)
--   * the move panel to the right: count – +, rank J Q K A, Raise, Call Bluff, Forfeit
--   * the claim banner at the top centre with the turn timer
--   * the juice: "YOUR TURN" pop, TRUE!/BLUFF! slam with a shake and a count-up of the
--     matching cards, hot-streak flames, and a confetti burst for a win
-- Moves are requests to the server (Bluff_Act / Bluff_Forfeit), which checks them.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local CalledBluff = require(ReplicatedStorage.Shared.Games.CalledBluff)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Button = require(script.Parent.Parent.Components.Button)
local Toast = require(script.Parent.Parent.Components.Toast)
local PlayingCard = require(script.Parent.Parent.Components.PlayingCard)

local BluffHud = {}

BluffHud.BOT_EMOJI = "🤖"

local CENTER_OFFSET = 0 -- screen centre, lined up with the room header
local CARD_W = 92
local CARD_H = math.floor(CARD_W * 1.4)
local SPACING = 70 -- between card centres
local HAND_W = 5 * SPACING + CARD_W + 40
local HAND_H = CARD_H + 60
local TURN_SECONDS = 25
local GOLD = Theme.Color.Gold
local FIRE = { Color3.fromRGB(255, 214, 92), Color3.fromRGB(255, 120, 40), Color3.fromRGB(220, 40, 40) }

local current = nil
local built = false
local ui: any = {}
local pickRank = 1
local pickCount = 1
local busy = false
local streak = 0

-- Hand state: cards drawn in `order` (indexes into the server hand).
type CardView = {
	card: number,
	button: TextButton,
	scale: UIScale,
	x: number, -- current animated offsets
	y: number,
	rot: number,
	hover: boolean,
	sheen: UIGradient?, -- the card's reflective band
	shown: boolean, -- false until the dealer's card lands
	revealAt: number?,
}
local views: { CardView } = {}
local handKey = ""
local dragging: CardView? = nil
local dragStart: Vector2 = Vector2.zero
local dragFrom = 0

function BluffHud.claimText(claim): string
	local name = CalledBluff.RANKS[claim.rank]
	return `{claim.count} {name}{if claim.count == 1 then "" else "s"}`
end

local function nameOf(state, index: number): string
	local p = state.players[index]
	if not p then
		return "?"
	end
	if state.you == index then
		return "You"
	end
	return if p.bot then `{BluffHud.BOT_EMOJI} {p.name}` else p.name
end

local function invoke(name: string, ...)
	if busy then
		return
	end
	busy = true
	local ok, result = pcall(NetClient.invoke, name, ...)
	busy = false
	if not (ok and type(result) == "table" and result.ok) then
		local message = if ok
				and type(result) == "table"
				and result.message
			then result.message
			else "That move didn't go through."
		Toast.show(message, "error", 3)
	end
end

---------------------------------------------------------------- the hand
local function mouse(): Vector2
	return UserInputService:GetMouseLocation()
end

local function scale(): number
	return ui.handScale and ui.handScale.Scale or 1
end

-- Where card slot i of n rests (offsets from the hand's bottom centre).
local function rest(i: number, n: number): (number, number, number)
	local mid = (n + 1) / 2
	local d = i - mid
	return d * SPACING, -24 + d * d * 4, d * 5
end

-- `revealAt[i]`: server time card i lands in front of you (the dealer's deal); until
-- then it stays hidden, then pops into your hand.
local function rebuildHand(hand: { number }, revealAt: { number }?)
	for _, v in views do
		v.button:Destroy()
	end
	views = {}
	dragging = nil
	for i, card in hand do
		local face = PlayingCard.new(card, CARD_W, i)
		face.Name = "Face"
		face.Position = UDim2.fromScale(0, 0)
		local s = Instance.new("UIScale")
		local button: TextButton = Create("TextButton", {
			Name = `Card{i}`,
			Text = "",
			AutoButtonColor = false,
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 1),
			Size = UDim2.fromOffset(CARD_W, CARD_H),
			Position = UDim2.new(0.5, 0, 1, 200), -- deals in from below
			ZIndex = 10 + i,
			Children = { s },
			Parent = ui.hand,
		})
		face.Parent = button
		-- A soft shadow under each card.
		Create("Frame", {
			Name = "Shadow",
			BackgroundColor3 = Color3.new(0, 0, 0),
			BackgroundTransparency = 0.6,
			Position = UDim2.fromOffset(5, 7),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 0,
			Children = { Style.corner(9) },
			Parent = button,
		})
		face.ZIndex = 1
		local band = face:FindFirstChild("Sheen")
		local view: CardView = {
			card = card,
			button = button,
			scale = s,
			x = 0,
			y = 220,
			rot = 0,
			hover = false,
			sheen = band and band:FindFirstChild("Band") :: UIGradient?,
			shown = true,
		}
		local at = revealAt and revealAt[i]
		if at and workspace:GetServerTimeNow() < at then
			view.shown = false
			view.revealAt = at
			button.Visible = false
		end
		button.MouseEnter:Connect(function()
			view.hover = true
		end)
		button.MouseLeave:Connect(function()
			view.hover = false
		end)
		button.InputBegan:Connect(function(input)
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				dragging = view
				dragStart = mouse()
				dragFrom = view.x
			end
		end)
		-- Deal them in one after another.
		view.y = 260 + i * 40
		table.insert(views, view)
	end
end

local function sortHand()
	table.sort(views, function(a, b)
		local ra, rb = CalledBluff.rankOf(a.card), CalledBluff.rankOf(b.card)
		if ra ~= rb then
			return (if ra == 0 then 99 else ra) < (if rb == 0 then 99 else rb)
		end
		return a.card < b.card
	end)
end

-- Springs every card towards its slot each frame; the dragged card follows the mouse.
local function stepHand(dt: number)
	local n = #views
	if dragging then
		local dx = (mouse().X - dragStart.X) / scale()
		local x = dragFrom + dx
		-- Move it to the slot nearest where it's being held.
		local mid = (n + 1) / 2
		local slot = math.clamp(math.floor(x / SPACING + mid + 0.5), 1, n)
		local at = table.find(views, dragging)
		if at and at ~= slot then
			table.remove(views, at)
			table.insert(views, slot, dragging)
		end
	end
	local k = 1 - math.exp(-dt * 14)
	local now = workspace:GetServerTimeNow()
	for _, v in views do
		if not v.shown and v.revealAt and now >= v.revealAt then
			-- The dealer's card just landed: it drops into your hand.
			v.shown = true
			v.button.Visible = true
			v.y = -180
			v.scale.Scale = 1.25
			local tick = Instance.new("Sound")
			tick.SoundId = "rbxasset://sounds/clickfast.wav"
			tick.Volume = 0.4
			tick.PlaybackSpeed = 1.1 + math.random() * 0.2
			game:GetService("SoundService"):PlayLocalSound(tick)
		end
	end
	for i, v in views do
		local tx, ty, tr = rest(i, n)
		local lift = 0
		if v == dragging then
			tx = dragFrom + (mouse().X - dragStart.X) / scale()
			ty = -60
			tr = 0
		elseif v.hover then
			lift = -30
			tr = 0
		end
		local targetScale = if v == dragging then 1.12 elseif v.hover then 1.08 else 1
		local ty2 = ty + lift
		-- Settled cards aren't touched at all (no per-frame UI updates at rest).
		if
			math.abs(tx - v.x) > 0.3
			or math.abs(ty2 - v.y) > 0.3
			or math.abs(tr - v.rot) > 0.05
			or math.abs(targetScale - v.scale.Scale) > 0.002
		then
			v.x += (tx - v.x) * k
			v.y += (ty2 - v.y) * k
			v.rot += (tr - v.rot) * k
			v.scale.Scale += (targetScale - v.scale.Scale) * k
			v.button.Position = UDim2.new(0.5, math.floor(v.x + 0.5), 1, math.floor(v.y + 0.5))
			v.button.Rotation = v.rot
		end
		local z = if v == dragging then 50 else 10 + i
		if v.button.ZIndex ~= z then
			v.button.ZIndex = z
		end
		-- The light slides across the card as it tilts and as the mouse moves over it.
		if v.sheen then
			local b = v.button
			local centre = b.AbsolutePosition.X + b.AbsoluteSize.X / 2
			local towardMouse = (mouse().X - centre) / math.max(b.AbsoluteSize.X, 1)
			local sx = math.clamp(towardMouse * 0.35 + v.rot / 22 + (v.x / SPACING) * 0.12, -1.1, 1.1)
			v.sheen.Offset = Vector2.new(sx, 0)
		end
	end
end

---------------------------------------------------------------- build
local function pill(text: string, order: number, onClick: () -> ())
	local b: TextButton = Create("TextButton", {
		Text = text,
		TextSize = 13,
		FontFace = Theme.Font.BodyStrong,
		TextColor3 = Theme.Color.Text,
		AutoButtonColor = true,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(76, 26),
		LayoutOrder = order,
		Children = { Style.corner(Theme.Radius.Pill), Style.stroke(Theme.Color.Line) },
	})
	b.Activated:Connect(onClick)
	return b
end

local function build()
	built = true
	local main = Layers.get().Main

	-- Claim banner, top centre under the room header.
	local bannerWho = Style.text("Label", "", { LayoutOrder = 1, TextColor3 = Theme.Color.TextMuted })
	local bannerClaim = Style.text("Title", "", { LayoutOrder = 2, TextColor3 = Theme.Color.GoldSoft })
	-- The House Prize: what the last player standing gets (Table Chips, from the house).
	local prize = Create("TextLabel", {
		Name = "Prize",
		LayoutOrder = 0,
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = GOLD,
		BackgroundTransparency = 0.05,
		TextColor3 = Theme.Color.TextOnGold,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 14,
		Text = "",
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.padding(0, 12, 0, 12),
			Create("UIScale", { Name = "Pop" }),
		},
	})
	local timerFill: Frame = Create("Frame", {
		BackgroundColor3 = GOLD,
		Size = UDim2.fromScale(1, 1),
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	local banner: Frame = Create("Frame", {
		Name = "BluffBanner",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, CENTER_OFFSET, 0, 74),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(GOLD, 1, 0.5),
			Style.padding(8, 22, 10, 22),
			Style.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Center),
			prize,
			bannerWho,
			bannerClaim,
			Create("Frame", {
				Name = "Timer",
				BackgroundColor3 = Theme.Color.Base,
				Size = UDim2.fromOffset(220, 4),
				LayoutOrder = 3,
				Children = { Style.corner(Theme.Radius.Pill), timerFill },
			}),
		},
		Parent = main,
	})
	Layers.applyScale(banner)

	-- Bottom dock, centred on the room's centre line: [Sort/Shuffle] [hand] [move panel].
	local dock: Frame = Create("Frame", {
		Name = "BluffDock",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, CENTER_OFFSET, 1, -10),
		Size = UDim2.fromOffset(0, HAND_H),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				10,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Bottom
			),
		},
		Parent = main,
	})
	local handScale = Layers.applyScale(dock)
	local hand: Frame = Create("Frame", {
		Name = "BluffHand",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(HAND_W, HAND_H),
		LayoutOrder = 2,
		Parent = dock,
	})
	-- Hot streak glow under the hand.
	local flame: Frame = Create("Frame", {
		Name = "Flame",
		BackgroundColor3 = FIRE[2],
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 10),
		Size = UDim2.new(1, 40, 0, 90),
		BackgroundTransparency = 1,
		ZIndex = 0,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Create("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(FIRE[1], FIRE[3]),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.6, 0.55),
					NumberSequenceKeypoint.new(1, 0.25),
				}),
			}),
		},
		Parent = hand,
	})
	local streakLabel = Style.text("Heading", "", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -6),
		TextColor3 = FIRE[1],
		Visible = false,
		ZIndex = 60,
		Parent = hand,
	})
	local tools: Frame = Create("Frame", {
		Name = "Tools",
		BackgroundTransparency = 1,
		-- Same width as the move panel so the hand sits exactly in the middle.
		Size = UDim2.fromOffset(190, 28),
		LayoutOrder = 1,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Right),
			pill("Sort", 1, sortHand),
		},
		Parent = dock,
	})

	-- Move panel, right of the hand.
	local count = Style.text("Title", "1", {
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.fromOffset(44, 36),
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 2,
	})
	local function step(text: string, order: number, delta: number)
		local b: TextButton = Create("TextButton", {
			Text = text,
			TextSize = 20,
			FontFace = Theme.Font.BodyStrong,
			TextColor3 = Theme.Color.Text,
			AutoButtonColor = true,
			BackgroundColor3 = Theme.Color.Card,
			Size = UDim2.fromOffset(36, 36),
			LayoutOrder = order,
			Children = { Style.corner(Theme.Radius.Pill), Style.stroke(Theme.Color.Line) },
		})
		b.Activated:Connect(function()
			pickCount = math.max(1, pickCount + delta)
			BluffHud.render(current)
		end)
		return b
	end
	local rankButtons = {}
	local rankRow: Frame = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 56),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Bottom
			),
		},
	})
	for rank = 1, #CalledBluff.RANKS do
		local card = PlayingCard.new(rank + 10 * 2, 36, rank)
		local s = Instance.new("UIScale")
		s.Parent = card
		local b: TextButton = Create("TextButton", {
			Text = "",
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(36, 52),
			LayoutOrder = rank,
			Parent = rankRow,
		})
		card.Parent = b
		b.Activated:Connect(function()
			pickRank = rank
			BluffHud.render(current)
		end)
		rankButtons[rank] = { button = b, card = card, scale = s }
	end
	local raise =
		Button.new({ text = "Raise", variant = "primary", layoutOrder = 1, width = UDim.new(0, 150) })
	local call =
		Button.new({ text = "Call Bluff!", variant = "danger", layoutOrder = 2, width = UDim.new(0, 150) })
	local forfeit: TextButton = Create("TextButton", {
		Text = "Tag out",
		TextSize = 12,
		FontFace = Theme.Font.Body,
		TextColor3 = Theme.Color.TextMuted,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(150, 18),
		LayoutOrder = 5,
	})
	local waiting = Style.text("Meta", "", { LayoutOrder = 0, TextColor3 = Theme.Color.TextMuted })
	local panel: Frame = Create("Frame", {
		Name = "BluffMove",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.1,
		Size = UDim2.fromOffset(190, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(Theme.Color.Line),
			Style.padding(10, 12, 8, 12),
			Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center),
			waiting,
			Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(0, 36),
				AutomaticSize = Enum.AutomaticSize.X,
				LayoutOrder = 1,
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						6,
						Enum.HorizontalAlignment.Center,
						Enum.VerticalAlignment.Center
					),
					step("–", 1, -1),
					count,
					step("+", 3, 1),
				},
			}),
			rankRow,
			Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(150, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 3,
				Children = {
					Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center),
					raise.Instance,
					call.Instance,
				},
			}),
			forfeit,
		},
		Parent = dock,
	})
	raise.Activated:Connect(function()
		invoke("Bluff_Act", { kind = "raise", count = pickCount, rank = pickRank })
	end)
	call.Activated:Connect(function()
		invoke("Bluff_Act", { kind = "call" })
	end)
	local confirmUntil = 0
	forfeit.Activated:Connect(function()
		if os.clock() < confirmUntil then
			confirmUntil = 0
			invoke("Bluff_TagOut")
		else
			confirmUntil = os.clock() + 3
			forfeit.Text = "Click again to tag out"
			forfeit.TextColor3 = Theme.Color.Danger
			task.delay(3, function()
				forfeit.Text = "Tag out"
				forfeit.TextColor3 = Theme.Color.TextMuted
			end)
		end
	end)

	-- Big centre text for reveals and wins.
	local slam = Create("TextLabel", {
		Name = "BluffSlam",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, CENTER_OFFSET, 0.38, 0),
		Size = UDim2.fromOffset(700, 120),
		TextScaled = true,
		FontFace = Font.fromName("Montserrat", Enum.FontWeight.Heavy),
		Text = "",
		Visible = false,
		ZIndex = 80,
		Children = {
			Create("UIStroke", { Color = Color3.fromRGB(20, 10, 28), Thickness = 6 }),
			Create("UIScale", { Name = "Pop" }),
		},
		Parent = main,
	})
	local tally = Create("TextLabel", {
		Name = "BluffTally",
		BackgroundColor3 = Color3.fromRGB(12, 8, 18),
		BackgroundTransparency = 0.2,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, CENTER_OFFSET, 0.38, 80),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		TextSize = 26,
		FontFace = Font.fromName("Montserrat", Enum.FontWeight.Bold),
		TextColor3 = Theme.Color.Text,
		Text = "",
		Visible = false,
		ZIndex = 80,
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
			Create("UIPadding", { PaddingLeft = UDim.new(0, 20), PaddingRight = UDim.new(0, 20) }),
			Create("UIStroke", {
				Color = GOLD,
				Thickness = 1.5,
				Transparency = 0.4,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			}),
		},
		Parent = main,
	})

	-- Tag in: for people at the table who aren't playing, while AI players are in.
	local tagIn = Button.new({ text = "Tag in", variant = "primary", icon = "users", layoutOrder = 4 })
	tagIn.Instance.Parent = banner
	tagIn.Activated:Connect(function()
		invoke("Bluff_TagIn")
	end)

	ui = {
		tagIn = tagIn,
		main = main,
		banner = banner,
		bannerWho = bannerWho,
		bannerClaim = bannerClaim,
		prize = prize,
		timer = timerFill,
		hand = hand,
		dock = dock,
		handScale = handScale,
		flame = flame,
		streak = streakLabel,
		tools = tools,
		panel = panel,
		waiting = waiting,
		count = count,
		rankButtons = rankButtons,
		raise = raise,
		call = call,
		forfeit = forfeit,
		slam = slam,
		tally = tally,
	}

	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		t += dt
		if dock.Visible then
			stepHand(dt)
		end
		-- Flames flicker while you're on a streak.
		if streak >= 2 then
			flame.BackgroundTransparency = 0.15 + math.sin(t * 9) * 0.08 + math.sin(t * 23) * 0.05
			flame.Size = UDim2.new(1, 40 + math.sin(t * 5) * 8, 0, 90 + math.sin(t * 7) * 10)
		else
			flame.BackgroundTransparency = 1
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			dragging = nil
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			if current and current.active then
				BluffHud.render(current)
			end
		end
	end)
end

---------------------------------------------------------------- juice
local function pop(label: TextLabel, text: string, color: Color3, hold: number)
	label.Text = text
	label.TextColor3 = color
	label.Visible = true
	label.TextTransparency = 0
	local stroke = label:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Transparency = 0
	end
	local s = label:FindFirstChild("Pop") :: UIScale?
	if s then
		s.Scale = 2.6
		TweenService
			:Create(s, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
	end
	task.delay(hold, function()
		if label.Text == text then
			TweenService:Create(label, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
			local stroke = label:FindFirstChildOfClass("UIStroke")
			if stroke then
				TweenService:Create(stroke, TweenInfo.new(0.4), { Transparency = 1 }):Play()
			end
			task.delay(0.45, function()
				if label.Text == text then
					label.Visible = false
				end
			end)
		end
	end)
end

local function shake(strength: number)
	task.spawn(function()
		local frames = { ui.dock, ui.banner }
		local base = {}
		for i, f in frames do
			base[i] = f.Position
		end
		for k = 1, 10 do
			local a = strength * (1 - k / 10)
			for i, f in frames do
				f.Position = base[i] + UDim2.fromOffset(math.random(-a, a), math.random(-a, a))
			end
			task.wait(0.03)
		end
		for i, f in frames do
			f.Position = base[i]
		end
	end)
end

local function confetti()
	local colors = { GOLD, Theme.Color.Purple, Theme.Color.GoldSoft, Color3.fromRGB(255, 255, 255), FIRE[2] }
	for _ = 1, 70 do
		local piece = Create("Frame", {
			BackgroundColor3 = colors[math.random(1, #colors)],
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(math.random(6, 12), math.random(10, 18)),
			Position = UDim2.new(math.random(), 0, 0, -20),
			Rotation = math.random(0, 360),
			ZIndex = 90,
			Parent = ui.main,
		})
		local fall = TweenInfo.new(math.random(18, 32) / 10, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		TweenService:Create(piece, fall, {
			Position = UDim2.new(piece.Position.X.Scale + (math.random() - 0.5) * 0.2, 0, 1.1, 0),
			Rotation = piece.Rotation + math.random(-540, 540),
		}):Play()
		task.delay(3.4, function()
			piece:Destroy()
		end)
	end
end

-- Called with the server's reveal: slam, count-up, streak.
function BluffHud.onReveal(data, you: number?)
	if not built then
		return
	end
	local claim = data.claim
	local truth = data.actual >= claim.count
	pop(ui.slam, if truth then "TRUE!" else "BLUFF!", if truth then GOLD else Theme.Color.Danger, 2.2)
	shake(if truth then 6 else 12)
	-- Count the matching cards up, one tick at a time.
	ui.tally.Visible = true
	ui.tally.TextTransparency = 0
	ui.tally.BackgroundTransparency = 0.2
	task.spawn(function()
		local name = CalledBluff.RANKS[claim.rank]
		for n = 0, data.actual do
			ui.tally.Text = `{n} {name}{if n == 1 then "" else "s"} on the table · claimed {claim.count}`
			ui.tally.TextColor3 = if n >= claim.count then Theme.Color.GoldSoft else Color3.new(1, 1, 1)
			task.wait(0.16)
		end
		task.wait(1.6)
		TweenService
			:Create(ui.tally, TweenInfo.new(0.4), { TextTransparency = 1, BackgroundTransparency = 1 })
			:Play()
		task.wait(0.45)
		ui.tally.Visible = false
	end)
	if you then
		if data.taker == you then
			streak += 1
		elseif data.loser == you then
			streak = 0
		end
	end
	ui.streak.Visible = streak >= 2
	ui.streak.Text = `🔥 ON FIRE ×{streak}`
end

---------------------------------------------------------------- render
local wasMyTurn = false
local wasOver = false

function BluffHud.commas(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

function BluffHud.render(state)
	current = state
	if not built then
		build()
	end
	local active = state ~= nil and state.active == true
	local seatRow = ui.main:FindFirstChild("SeatRow")
	if seatRow then
		seatRow.Visible = not active -- the scoreboard and your hand take its place
	end
	ui.banner.Visible = active
	local me = game:GetService("Players").LocalPlayer
	local spot = me:GetAttribute("HR_Spot")
	local atTable = type(spot) == "string" and string.sub(spot, 1, 6) == "table:"
	local botSpot = false
	if active and state.phase == "claim" then
		for _, p in state.players do
			if p.bot and p.lives > 0 then
				botSpot = true
			end
		end
	end
	ui.tagIn.Instance.Visible = active and state.you == nil and atTable and botSpot
	local playing = active and state.you ~= nil and (state.players[state.you].lives > 0)
	ui.dock.Visible = playing
	ui.panel.Visible = state.phase == "claim"
	if not active then
		handKey = ""
		streak = 0
		wasOver = false
		return
	end

	-- The House Prize pill (pops when it grows; purple on a lucky round).
	local amount = state.prize or 0
	local text = if state.lucky
		then `✦ LUCKY GAME · HOUSE PRIZE {BluffHud.commas(amount)} ✦`
		else `HOUSE PRIZE · {BluffHud.commas(amount)} CHIPS`
	ui.prize.Visible = amount > 0
	if ui.prize.Text ~= text then
		ui.prize.Text = text
		ui.prize.BackgroundColor3 = if state.lucky then Theme.Color.Purple else GOLD
		ui.prize.TextColor3 = if state.lucky then Theme.Color.Text else Theme.Color.TextOnGold
		local scale = ui.prize.Pop
		scale.Scale = 1.35
		game:GetService("TweenService")
			:Create(
				scale,
				TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			:Play()
	end

	local claim = state.claim
	if state.phase == "over" then
		local w = state.winner
		ui.bannerWho.Text = "MATCH OVER"
		ui.bannerClaim.Text = if w then `{nameOf(state, w)} won!` else "Thanks for playing"
		if not wasOver then
			wasOver = true
			if w and w == state.you then
				pop(ui.slam, "WINNER!", GOLD, 3)
				confetti()
			end
		end
	elseif claim then
		ui.bannerWho.Text = `{string.upper(nameOf(state, claim.by))} CLAIMS AT LEAST`
		ui.bannerClaim.Text = BluffHud.claimText(claim)
	else
		ui.bannerWho.Text = `ROUND {state.round} · {state.cardsInPlay} CARDS IN PLAY`
		ui.bannerClaim.Text = if state.turn == state.you
			then "Make the first claim"
			else "Waiting for the first claim"
	end
	local left = math.max(0, (state.deadline or 0) - workspace:GetServerTimeNow())
	local myTurn = state.you ~= nil
		and state.turn == state.you
		and state.phase == "claim"
		and not state.revealing
	ui.timer.Size = UDim2.fromScale(if myTurn then math.clamp(left / TURN_SECONDS, 0, 1) else 0, 1)
	if myTurn and not wasMyTurn then
		pop(ui.slam, "YOUR TURN", Theme.Color.GoldSoft, 0.9)
		for _, v in views do
			v.y -= 28 -- the hand hops
		end
	end
	wasMyTurn = myTurn

	-- Hand (rebuilt only when a new hand is dealt).
	local dealKey = if state.deal then tostring(state.deal.start) else ""
	local key = if state.hand then `{dealKey}:{state.round}:{table.concat(state.hand, ",")}` else ""
	if key ~= handKey then
		handKey = key
		local revealAt = nil
		local d = state.deal
		if d and d.start and state.you then
			local counts = {}
			for i, p in state.players do
				counts[i] = p.cards
			end
			local mine = CalledBluff.landTimes(counts, d.first, d.shuffle)[state.you]
			if mine then
				revealAt = {}
				for c, t in mine do
					revealAt[c] = d.start + t
				end
			end
		end
		rebuildHand(state.hand or {}, revealAt)
	end

	-- Move panel.
	ui.waiting.Visible = not myTurn
	ui.waiting.Text = if state.revealing then "Cards up!" else `{nameOf(state, state.turn)}'s turn`
	if myTurn then
		local minimum = CalledBluff.minimumCount(claim, pickRank, state.cardsInPlay)
		if minimum and pickCount < minimum then
			pickCount = minimum
		end
	end
	pickCount = math.clamp(pickCount, 1, math.max(1, state.cardsInPlay))
	local legal = myTurn and CalledBluff.isHigher(claim, pickCount, pickRank, state.cardsInPlay)
	ui.count.Text = tostring(pickCount)
	ui.raise:setText(`Raise to {pickCount} {CalledBluff.RANK_LETTERS[pickRank]}`)
	ui.raise:setDisabled(not legal)
	ui.call:setDisabled(not (myTurn and claim ~= nil))
	for rank, b in ui.rankButtons do
		local on = rank == pickRank
		b.scale.Scale = if on then 1.12 else 0.92
		b.card.Position = UDim2.fromOffset(0, if on then -4 else 0)
	end
end

return BluffHud
