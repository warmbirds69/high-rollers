--!nonstrict
-- Called Bluff on your screen while a match runs:
--   * your hand: a big fan of real cards at the bottom. Cards lift when you hover,
--     sway a little, and you can drag them into any order, or Sort them
--     (order is only on your screen; the server doesn't care)
--   * the move panel to the right, only on your turn: count – +, rank J Q K A, Raise,
--     Call Bluff. Tag out sits on the left with Sort
--   * the match strip: one slim line at the very top with the prize, the claim, whose
--     turn it is and the turn timer. It turns purple on your turn and tells the reveal
--   * the juice: a small TRUE!/BLUFF! slam under the strip, hot-streak flames, and a
--     confetti burst for a win
-- Nothing here may sit over the middle of the table: that belongs to the 3D game. Off
-- turn the hand sinks, with its corners still showing; hover to bring it up.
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
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Button = require(script.Parent.Parent.Components.Button)
local Toast = require(script.Parent.Parent.Components.Toast)
local PlayingCard = require(script.Parent.Parent.Components.PlayingCard)
local Sfx = require(script.Parent.Parent.Parent.Controllers.Sfx)

local BluffHud = {}

local CENTER_OFFSET = 0 -- screen centre, lined up with the room header
local CARD_W = 92
local CARD_H = math.floor(CARD_W * 1.4)
local SPACING = 70 -- between card centres
local HAND_W = 5 * SPACING + CARD_W + 40
local HAND_H = CARD_H + 60
local TUCK = 58 -- how far the hand sinks when it isn't your turn
local STRIP_H = 44
local INFO_H = 26 -- the line under the strip that says what's at stake
local STRIP_TOP = 4 -- in a match the room header hides and the strip takes its place
local STRIP_BELOW_HEADER = 70 -- spectators keep the header, so the strip goes under it
local PHONE_HAND = 0.86 -- of the normal scale, so the move panel fits beside the hand
local PHONE_MOVE = 1.1 -- the move panel stays easy to hit
local PHONE_INFO_W = 420 -- the explanation line wraps at this width
local TURN_SECONDS = 10 -- matches the server (CalledBluffService)
local GOLD = Theme.Color.Gold
local FIRE = { Color3.fromRGB(255, 214, 92), Color3.fromRGB(255, 120, 40), Color3.fromRGB(220, 40, 40) }

local current = nil
local built = false
local ui: any = {}
local pickRank = 1
local pickCount = 1
local busy = false
local streak = 0
local tucked = false
-- What the strip says while a call is being settled.
local revealLine: { who: string, text: string, color: Color3 }? = nil
local revealToken = 0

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
	return p.name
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
	local inUse = dragging ~= nil
	for _, v in views do
		inUse = inUse or v.hover
	end
	local sink = if tucked and not inUse then TUCK else 0
	for _, v in views do
		if not v.shown and v.revealAt and now >= v.revealAt then
			-- The dealer's card just landed: it drops into your hand.
			v.shown = true
			v.button.Visible = true
			v.y = -180
			v.scale.Scale = 1.25
			Sfx.play("cardHand")
		end
	end
	for i, v in views do
		local tx, ty, tr = rest(i, n)
		ty += sink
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
	local b = Button.new({ text = text, variant = "secondary", layoutOrder = order, width = UDim.new(0, 84) })
	b.Activated:Connect(onClick)
	return b.Instance
end

local function build()
	built = true
	local main = Layers.get().Main

	-- Match strip: one line, top centre.
	local bannerWho = Style.text("Meta", "", { LayoutOrder = 2, TextColor3 = Theme.Color.TextMuted })
	local bannerClaim = Style.text("Heading", "", {
		LayoutOrder = 3,
		TextSize = 20,
		TextColor3 = Theme.Color.GoldSoft,
	})
	local bannerTurn = Style.text("Button", "", {
		LayoutOrder = 4,
		TextSize = 15,
		TextColor3 = Theme.Color.Text,
	})
	Chunky.ink(bannerClaim, 2)
	Chunky.ink(bannerTurn, 1.5)
	-- The House Prize: what the last player standing gets (Table Chips, from the house).
	local prize = Create("TextLabel", {
		Name = "Prize",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Color.Purple,
		TextColor3 = Theme.Color.Text,
		FontFace = Theme.Font.Button,
		TextSize = 13,
		Text = "",
		Children = {
			Style.corner(8),
			Chunky.outline(2),
			Chunky.rim(Theme.Color.PurpleSoft, 0, 1.5),
			Chunky.ink(nil),
			Style.padding(0, 10, 0, 10),
			Create("UIScale", { Name = "Pop" }),
		},
	})
	local timerFill: Frame = Create("Frame", {
		Name = "Timer",
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -4),
		Size = UDim2.new(0, 0, 0, 3),
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	local bannerRow: Frame = Create("Frame", {
		Name = "Row",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.padding(0, 14, 2, 14),
			Style.list(
				Enum.FillDirection.Horizontal,
				10,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
			prize,
			bannerWho,
			bannerClaim,
			bannerTurn,
		},
	})
	local banner: Frame = Create("Frame", {
		Name = "BluffBanner",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, CENTER_OFFSET, 0, STRIP_TOP),
		Size = UDim2.fromOffset(0, STRIP_H),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(),
			Chunky.rim(GOLD),
			bannerRow,
			timerFill,
		},
		Parent = main,
	})
	Layers.applyScale(banner)

	-- What's going on and what's at stake, in plain words, under the strip.
	local info = Create("TextLabel", {
		Name = "BluffInfo",
		BackgroundColor3 = Theme.Color.Base,
		BackgroundTransparency = 0.15,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, CENTER_OFFSET, 0, STRIP_TOP + STRIP_H + 4),
		Size = UDim2.fromOffset(0, INFO_H),
		AutomaticSize = Enum.AutomaticSize.X,
		TextColor3 = Theme.Color.Text,
		FontFace = Theme.Font.Body,
		TextSize = 14,
		RichText = true,
		Text = "",
		Visible = false,
		Children = { Style.corner(8), Style.padding(0, 12, 0, 12) },
		Parent = main,
	})
	Layers.applyScale(info)
	local infoWidth: UISizeConstraint = Create("UISizeConstraint", { Parent = info })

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
	local handScale: UIScale = Create("UIScale", { Parent = dock })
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
	local forfeit: TextButton = Create("TextButton", {
		Text = "Tag out",
		TextSize = 13,
		FontFace = Theme.Font.Label,
		TextColor3 = Theme.Color.TextMuted,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(150, 34),
		LayoutOrder = 2,
		BackgroundColor3 = Theme.Color.ButtonDark,
		TextXAlignment = Enum.TextXAlignment.Right,
		Children = { Chunky.ink(nil), Style.corner(Theme.Radius.Control) },
	})
	local toolsList = Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Right)
	local toolsScale: UIScale = Create("UIScale", {})
	local tools: Frame = Create("Frame", {
		Name = "Tools",
		BackgroundTransparency = 1,
		-- Same width as the move panel so the hand sits exactly in the middle.
		Size = UDim2.fromOffset(196, 80),
		LayoutOrder = 1,
		Children = {
			toolsList,
			toolsScale,
			pill("Sort", 1, sortHand),
			forfeit,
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
	Chunky.ink(count, 3)
	local function step(text: string, order: number, delta: number)
		local b = Button.new({
			text = text,
			variant = "secondary",
			size = "large",
			layoutOrder = order,
			width = UDim.new(0, 44),
		})
		b.Instance.Size = UDim2.fromOffset(44, 40)
		b.Activated:Connect(function()
			pickCount = math.max(1, pickCount + delta)
			BluffHud.render(current)
		end)
		return b.Instance
	end
	local rankButtons = {}
	local rankRow: Frame = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 44),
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
		-- One big letter per rank: a whole card is unreadable this small.
		local letter = Style.text("Title", CalledBluff.RANK_LETTERS[rank], {
			TextSize = 24,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.46),
		})
		Chunky.ink(letter, 2.5)
		local b: TextButton = Create("TextButton", {
			Name = `Rank_{CalledBluff.RANK_LETTERS[rank]}`,
			Text = "",
			AutoButtonColor = false,
			Size = UDim2.fromOffset(37, 44),
			LayoutOrder = rank,
			Children = { Style.corner(8), letter },
			Parent = rankRow,
		})
		local rim = Chunky.dress(b)
		b.Activated:Connect(function()
			pickRank = rank
			BluffHud.render(current)
		end)
		rankButtons[rank] = { button = b, rim = rim }
	end
	local raise =
		Button.new({ text = "Raise", variant = "primary", layoutOrder = 1, width = UDim.new(0, 166) })
	local call =
		Button.new({ text = "Call Bluff!", variant = "danger", layoutOrder = 2, width = UDim.new(0, 166) })
	-- The slot keeps its width while the panel is hidden, so the hand stays centred.
	local slot: Frame = Create("Frame", {
		Name = "MoveSlot",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(196, HAND_H),
		LayoutOrder = 3,
		Parent = dock,
	})
	local risk: TextLabel = Create("TextLabel", {
		Name = "Risk",
		LayoutOrder = 4,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(166, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		TextColor3 = Theme.Color.TextMuted,
		FontFace = Theme.Font.Body,
		TextSize = 12,
		Text = "",
	})
	local panel: Frame = Create("Frame", {
		Name = "BluffMove",
		BackgroundColor3 = Theme.Color.Panel,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(196, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Chunky.outline(),
			Chunky.rim(GOLD),
			Style.padding(10, 12, 10, 12),
			Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center),
			Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(0, 40),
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
				Size = UDim2.fromOffset(166, 0),
				AutomaticSize = Enum.AutomaticSize.Y,
				LayoutOrder = 3,
				Children = {
					Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center),
					raise.Instance,
					call.Instance,
				},
			}),
			risk,
		},
		Parent = slot,
	})
	local panelScale: UIScale = Create("UIScale", { Parent = panel })

	-- A phone has no room for tools, hand and move panel in one row: the hand keeps the
	-- middle, the tools go to the bottom left corner and the move panel to the right one.
	local function layOut()
		local phone = Viewport.isPhone()
		local base = Layers.Scale:get()
		local edge = Layers.Edge:get()
		handScale.Scale = if phone then base * PHONE_HAND else base
		toolsScale.Scale = if phone then base else 1
		panelScale.Scale = if phone then base * PHONE_MOVE else 1
		slot.Visible = not phone
		tools.Parent = if phone then main else dock
		tools.AnchorPoint = Vector2.new(0, 1)
		tools.Position = UDim2.new(0, 60 - edge.X, 1, -8)
		tools.Size = if phone then UDim2.fromOffset(84, 86) else UDim2.fromOffset(196, 80)
		toolsList.HorizontalAlignment = if phone
			then Enum.HorizontalAlignment.Left
			else Enum.HorizontalAlignment.Right
		-- The same words as text on a computer, a button to tap on a phone.
		forfeit.Size = if phone then UDim2.fromOffset(84, 40) else UDim2.fromOffset(150, 34)
		forfeit.BackgroundTransparency = if phone then 0.2 else 1
		forfeit.TextXAlignment = if phone then Enum.TextXAlignment.Center else Enum.TextXAlignment.Right
		forfeit.TextWrapped = phone
		forfeit.TextColor3 = if phone then Theme.Color.Text else Theme.Color.TextMuted
		rankRow.Size = UDim2.fromOffset(0, if phone then 50 else 44)
		for _, entry in rankButtons do
			entry.button.Size = UDim2.fromOffset(37, if phone then 50 else 44)
		end
		panel.Parent = if phone then main else slot
		panel.ZIndex = if phone then 3 else 1
		panel.AnchorPoint = Vector2.new(if phone then 1 else 0, 1)
		panel.Position = if phone then UDim2.new(1, edge.Y - 4, 1, -8) else UDim2.fromScale(0, 1)
		risk.Visible = not phone -- the line under the strip says it too
		info.TextWrapped = phone
		infoWidth.MaxSize = Vector2.new(if phone then PHONE_INFO_W else math.huge, math.huge)
		info.AutomaticSize = if phone then Enum.AutomaticSize.XY else Enum.AutomaticSize.X
	end
	Layers.Scale.Changed:Connect(layOut)
	Layers.Edge.Changed:Connect(layOut)
	Viewport.Breakpoint.Changed:Connect(layOut)
	layOut()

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
			forfeit.Text = if Viewport.isPhone() then "Tap again" else "Click again to tag out"
			forfeit.TextColor3 = Theme.Color.Danger
			task.delay(3, function()
				forfeit.Text = "Tag out"
				forfeit.TextColor3 = if Viewport.isPhone() then Theme.Color.Text else Theme.Color.TextMuted
			end)
		end
	end)

	-- Reveals and wins: under the strip, above the table.
	local slam = Create("TextLabel", {
		Name = "BluffSlam",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, CENTER_OFFSET, 0, STRIP_TOP + STRIP_H + 8),
		Size = UDim2.fromOffset(360, 58),
		TextScaled = true,
		FontFace = Font.fromName("Montserrat", Enum.FontWeight.Heavy),
		Text = "",
		Visible = false,
		ZIndex = 80,
		Children = {
			Create("UIStroke", { Color = Color3.fromRGB(20, 10, 28), Thickness = 4 }),
			Create("UIScale", { Name = "Pop" }),
		},
		Parent = main,
	})
	-- Tag in: for people at the table who aren't playing, while AI players are in.
	local tagIn = Button.new({ text = "Tag in", variant = "primary", art = "players", layoutOrder = 5 })
	tagIn.Instance.Parent = bannerRow
	tagIn.Activated:Connect(function()
		invoke("Bluff_TagIn")
	end)

	ui = {
		tagIn = tagIn,
		main = main,
		banner = banner,
		bannerWho = bannerWho,
		bannerClaim = bannerClaim,
		bannerTurn = bannerTurn,
		prize = prize,
		timer = timerFill,
		hand = hand,
		dock = dock,
		handScale = handScale,
		flame = flame,
		streak = streakLabel,
		tools = tools,
		panel = panel,
		count = count,
		rankButtons = rankButtons,
		raise = raise,
		call = call,
		forfeit = forfeit,
		slam = slam,
		info = info,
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
		s.Scale = 1.8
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
		local base = ui.dock.Position
		for k = 1, 10 do
			local a = strength * (1 - k / 10)
			ui.dock.Position = base + UDim2.fromOffset(math.random(-a, a), math.random(-a, a))
			task.wait(0.03)
		end
		ui.dock.Position = base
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

-- Called with the server's reveal: slam, count-up and result in the strip, streak.
function BluffHud.onReveal(data, you: number?)
	if not built then
		return
	end
	local claim = data.claim
	local truth = data.actual >= claim.count
	pop(ui.slam, if truth then "TRUE!" else "BLUFF!", if truth then GOLD else Theme.Color.Danger, 1.3)
	shake(if truth then 6 else 12)
	revealToken += 1
	local token = revealToken
	local function say(who: string, text: string, color: Color3)
		revealLine = { who = who, text = text, color = color }
		BluffHud.render(current)
	end
	local function name(index: number): string
		return if index == you then "You" else data.names[index] or "?"
	end
	task.spawn(function()
		-- Count the matching cards up, one tick at a time.
		local rank = CalledBluff.RANKS[claim.rank]
		for n = 0, data.actual do
			if revealToken ~= token then
				return
			end
			say(
				`CLAIMED {claim.count}`,
				`{n} {rank}{if n == 1 then "" else "s"} on the table`,
				if n >= claim.count then Theme.Color.GoldSoft else Theme.Color.Text
			)
			task.wait(0.16)
		end
		task.wait(1.2)
		if revealToken ~= token then
			return
		end
		local amount = (data.lost or 1) * ((current and current.chipValue) or 10)
		local lost = if data.loser == you
			then `You lose {amount} chips`
			else `{name(data.loser)} loses {amount} chips`
		local out = if not data.eliminated
			then ""
			elseif data.loser == you then " and are out"
			else " and is out"
		say(
			if truth then "THE CLAIM WAS TRUE" else "IT WAS A BLUFF",
			`{lost} to {if data.taker == you then "you" else name(data.taker)}{out}`,
			Theme.Color.GoldSoft
		)
		task.wait(2)
		if revealToken == token then
			revealLine = nil
			BluffHud.render(current)
		end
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
	local phone = Viewport.isPhone()
	ui.tools.Visible = playing
	local header = ui.main:FindFirstChild("RoomHeader")
	local top = if header and header.Visible then STRIP_BELOW_HEADER else STRIP_TOP
	local s = Layers.Scale:get()
	ui.banner.Position = UDim2.new(0.5, CENTER_OFFSET, 0, top * s)
	ui.info.Position = UDim2.new(0.5, CENTER_OFFSET, 0, (top + STRIP_H + 4) * s)
	ui.info.Visible = active
	ui.slam.Position = UDim2.new(0.5, CENTER_OFFSET, 0, (top + STRIP_H + INFO_H + 12) * s)
	-- Notices start lower while a spectator has both the header and the strip.
	Toast.setTop(if active and top == STRIP_BELOW_HEADER then 184 elseif active and phone then 152 else nil)
	if not active then
		ui.panel.Visible = false
		ScreenState.MyTurn:set(false)
		handKey = ""
		streak = 0
		wasOver = false
		wasMyTurn = false
		revealLine = nil
		revealToken += 1
		return
	end

	-- The House Prize pill (pops when it grows; gold on a lucky round).
	local amount = state.prize or 0
	local text = if state.lucky
		then `✦ LUCKY · PRIZE {BluffHud.commas(amount)} ✦`
		else `PRIZE {BluffHud.commas(amount)}`
	ui.prize.Visible = amount > 0
	if ui.prize.Text ~= text then
		ui.prize.Text = text
		ui.prize.BackgroundColor3 = if state.lucky then GOLD else Theme.Color.Purple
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
	local over = state.phase == "over"
	-- Nobody can move while cards are being shown or dealt.
	local paused = state.revealing or state.dealing
	local myTurn = state.you ~= nil and state.turn == state.you and not over and not paused
	local claimColor = Theme.Color.GoldSoft
	if over and not wasOver then
		wasOver = true
		if state.you and table.find(state.winners or { state.winner }, state.you) then
			pop(ui.slam, "WINNER!", GOLD, 3)
			confetti()
		end
	end
	if revealLine then
		ui.bannerWho.Text = revealLine.who
		ui.bannerClaim.Text = revealLine.text
		claimColor = revealLine.color
	elseif over then
		local w = state.winner
		ui.bannerWho.Text = "MATCH OVER"
		local ws = state.winners or (if w then { w } else {})
		if #ws > 1 then
			local names = {}
			for _, i in ws do
				table.insert(names, nameOf(state, i))
			end
			ui.bannerClaim.Text = `Tie: {table.concat(names, " & ")} share it`
		else
			ui.bannerClaim.Text = if w then `{nameOf(state, w)} won!` else "Thanks for playing"
		end
	elseif claim then
		ui.bannerWho.Text = `{string.upper(nameOf(state, claim.by))} CLAIMED AT LEAST`
		ui.bannerClaim.Text = BluffHud.claimText(claim)
	else
		ui.bannerWho.Text = `ROUND {state.round}/{state.rounds or state.round} · {state.cardsInPlay} CARDS`
		ui.bannerClaim.Text = if state.dealing
			then "Dealing the cards"
			elseif myTurn then "Make the first claim"
			else "No claim yet"
	end
	ui.bannerClaim.TextColor3 = claimColor
	ui.bannerTurn.Visible = not over and not paused and revealLine == nil
	ui.bannerTurn.Text = if myTurn then "Your turn" else `{nameOf(state, state.turn)}'s turn`
	ui.bannerWho.TextColor3 = if myTurn then Theme.Color.Text else Theme.Color.TextMuted
	ui.banner.BackgroundColor3 = if myTurn then Theme.Color.Purple else Theme.Color.Panel
	local left = math.max(0, (state.deadline or 0) - workspace:GetServerTimeNow())
	local share = if myTurn then math.clamp(left / TURN_SECONDS, 0, 1) else 0
	ui.timer.Size = UDim2.new(share, -28 * share, 0, 3)
	ui.timer.Visible = share > 0
	if myTurn and not wasMyTurn then
		for _, v in views do
			v.y -= 28 -- the hand hops
		end
	end
	wasMyTurn = myTurn
	tucked = not myTurn
	ui.panel.Visible = myTurn
	ScreenState.MyTurn:set(myTurn)
	ui.forfeit.Visible = not over
	-- Nothing to sort while the cards are face up on the table.
	ui.tools.Button.Visible = state.hand ~= nil and #state.hand > 0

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

	-- The line under the strip: what the claim means, what you can do, what it costs,
	-- who's ahead and what the winner gets.
	local risk = (state.loss or 1) * (state.chipValue or 10)
	local riskText = `<font color="#FF8A8A"><b>{risk} chips</b></font>`
	local prizeText = `<font color="#F2D27A"><b>House Prize {BluffHud.commas(state.prize or 0)}</b></font>`
	local rounds = state.rounds or state.round
	local lastRound = state.round >= rounds
	local leader, best, tied = nil, -1, false
	for i, p in state.players do
		if p.lives > best then
			leader, best, tied = i, p.lives, false
		elseif p.lives == best then
			tied = true
		end
	end
	local chips = best * (state.chipValue or 10)
	local ahead = if not leader
		then ""
		elseif tied then `Tied at {chips} chips`
		elseif leader == state.you then `<b>You lead</b> with {chips} chips`
		else `<b>{nameOf(state, leader)}</b> leads with {chips} chips`
	local info
	if over then
		info = `The winner takes the {prizeText} and keeps their match chips.`
	elseif revealLine or state.revealing then
		info = `Every hand is shown: counting the cards (Jokers count as any rank).`
	elseif state.dealing then
		info =
			`Round {state.round} of {rounds}: the dealer is dealing. A lost call this round costs {riskText}.`
	elseif myTurn and claim and phone then
		info = `At least <b>{BluffHud.claimText(claim)}</b> on the whole table, Jokers count? `
			.. `<b>Call Bluff</b> or raise. Get it wrong and you lose {riskText}.`
	elseif myTurn and claim then
		local who = nameOf(state, claim.by)
		local what = BluffHud.claimText(claim)
		info = `{who} says the whole table has at least <b>{what}</b> (Jokers count). `
			.. `<b>Call Bluff</b> if you don't believe it: fewer, and {who} loses {riskText}; `
			.. `that many or more, and you lose {riskText}. Or raise.`
	elseif myTurn then
		local minimum = CalledBluff.openingCount(state.cardsInPlay)
		info = `You start: claim how many of one rank are on the <b>whole table</b> (at least {minimum}, Jokers count). `
			.. `Lose the call and it costs {riskText}.`
	elseif phone then
		info = `{if lastRound then "<b>LAST ROUND</b>" else `Round {state.round} of {rounds}`} · {ahead}`
	else
		info = `{if lastRound then "<b>LAST ROUND</b> · " else `Round {state.round} of {rounds} · `}`
			.. `Lost call: {riskText} · {ahead} · Winner gets the {prizeText} + their chips`
	end
	if ui.info.Text ~= info then
		ui.info.Text = info
	end
	ui.panel.Risk.Text = if claim
		then `Call wrong, or get caught bluffing: −{risk} chips`
		else `Get caught bluffing: −{risk} chips`

	-- Move panel.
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
		b.button.BackgroundColor3 = if on then Theme.Color.PurpleBright else Theme.Color.ButtonDark
		b.rim.Color = if on then Theme.Color.PurpleSoft else Theme.Color.Rim
	end
end

return BluffHud
