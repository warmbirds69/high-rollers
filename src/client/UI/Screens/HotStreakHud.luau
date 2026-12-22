--!nonstrict
-- Hot Streak on screen. Draws only what the server sends (Streak_State / Streak_Played):
--   banner (top centre): round, the suit in play, whose turn it is and their clock,
--                        plus Tag in for people at the table who aren't playing
--   hand (bottom centre): your cards; click to pick them (the numbers show the order
--                        they go down: the first must match, the last sets the suit),
--                        playable cards glow; Play / Draw beside them; a suit picker
--                        for 8s; Tag out (click twice)
--   score show (centre): the play's name, the base counting up, x multiplier, the
--                        score slamming in, chips earned and the streak
--   chip stack (left of the hand): ChipStack component, your match chips. Click it to
--                        pick them all, or drag across them to pick some; then click a
--                        card to put them on it. The card spins, flashes and shows its
--                        modifier (Holo x1.5 rare, Gold Foil +10 common).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local HotStreak = require(ReplicatedStorage.Shared.Games.HotStreak)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Button = require(script.Parent.Parent.Components.Button)
local Toast = require(script.Parent.Parent.Components.Toast)
local PlayingCard = require(script.Parent.Parent.Components.PlayingCard)
local ChipStack = require(script.Parent.Parent.Components.ChipStack)
local RoomCamera = require(script.Parent.Parent.Parent.Controllers.RoomCamera)

local HotStreakHud = {}

local GOLD = Theme.Color.Gold
local FIRE = Color3.fromRGB(255, 132, 38)
local PURPLE = Color3.fromRGB(168, 120, 255)
local HEAVY = Font.fromName("Montserrat", Enum.FontWeight.Heavy)
local SUITS = { "♠", "♥", "♦", "♣" }
local CARD_W = 84

local ui = nil
local current = nil
local selected: { number } = {}
local chosenSuit: number? = nil
local cardViews: { [number]: Frame } = {}
local sending = false
local hovered: number? = nil -- hand card under the mouse
local forging = false
local forgeCard: (card: number) -> ()
local stepReveal: (card: number, sp: any, view: any) -> (number, number, number)

local function sound(speed: number, volume: number, id: string?)
	local s = Instance.new("Sound")
	s.SoundId = id or "rbxasset://sounds/clickfast.wav"
	s.Volume = volume
	s.PlaybackSpeed = speed
	SoundService:PlayLocalSound(s)
end
local HOLO_COLORS = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 90, 160)),
	ColorSequenceKeypoint.new(0.25, Color3.fromRGB(255, 220, 90)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(90, 255, 170)),
	ColorSequenceKeypoint.new(0.75, Color3.fromRGB(90, 170, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 110, 255)),
})

local function invoke(name: string, payload: any?): boolean
	local ok, result = pcall(NetClient.invoke, name, payload)
	if ok and type(result) == "table" and result.ok then
		return true
	end
	Toast.show(
		if ok and type(result) == "table" and result.message then result.message else "That didn't work.",
		"error",
		3
	)
	return false
end

local function modOf(card: number): string?
	local mods = current and current.mods
	return mods and mods[tostring(card)]
end

local function myTurn(): boolean
	return current ~= nil
		and current.active
		and current.you ~= nil
		and current.phase == "play"
		and current.turn == current.you
		and not current.busy
end

-- A stand-in state for the shared rules, so the client can tell what's playable.
local function rulesState()
	local players = {}
	players[current.you] = { hand = current.hand or {} }
	return { players = players, discard = { current.top }, suit = current.suit }
end

local function canPlay(cards: { number }): string?
	if not current or not current.you or not current.top then
		return "Not in a match."
	end
	local wild = #cards > 0 and HotStreak.rankOf(cards[1]) == HotStreak.WILD_RANK
	return HotStreak.checkPlay(rulesState(), current.you, cards, if wild then (chosenSuit or 0) else nil)
end

local function playable(card: number): boolean
	if canPlay({ card }) == nil then
		return true
	end
	-- Part of a set that leads with a matching card.
	for _, other in current.hand or {} do
		if
			other ~= card
			and HotStreak.rankOf(other) == HotStreak.rankOf(card)
			and canPlay({ other }) == nil
		then
			return true
		end
	end
	return false
end

local function comboName(cards: { number }): string
	local letter = HotStreak.label(cards[1])
	local plural = if letter == "6" then "6es" else `{letter}s`
	if #cards == 1 then
		return `Single {letter}`
	elseif #cards == 2 then
		return `Pair of {plural}`
	elseif #cards == 3 then
		return `Three {plural}`
	end
	return `Four {plural}!`
end

local function refreshControls()
	if not ui then
		return
	end
	local mine = myTurn()
	local wild = #selected > 0 and HotStreak.rankOf(selected[1]) == HotStreak.WILD_RANK
	ui.suits.Visible = mine and wild
	local problem = if #selected == 0 then "Pick cards" else canPlay(selected)
	if wild and chosenSuit == nil then
		problem = "Pick a suit"
	end
	ui.play:setDisabled(not mine or problem ~= nil or sending)
	ui.play:setText(if #selected > 0 and problem == nil then `Play {comboName(selected)}` else "Play")
	ui.draw:setDisabled(not mine or sending)
	for i, b in ui.suitButtons do
		b.Edge.Thickness = if chosenSuit == i - 1 then 3 else 0
	end
	local picked = ui.stack.picked
	local chips = current
			and current.you
			and current.players[current.you]
			and current.players[current.you].chips
		or 0
	if picked >= HotStreak.FORGE_MIN then
		local holo = math.floor(HotStreak.forgeOdds(picked).holo * 100 + 0.5)
		ui.hint.Text = `<font color="#A878FF">{picked} chips</font> picked · click a card · Holo {holo}%`
	elseif picked > 0 then
		ui.hint.Text = `Pick at least {HotStreak.FORGE_MIN} chips`
	elseif mine and #selected > 0 and problem then
		ui.hint.Text = problem
	elseif mine and #selected == 0 then
		ui.hint.Text = "Pick matching cards, then Play"
	elseif mine then
		ui.hint.Text = "Play it to keep your streak"
	elseif chips >= HotStreak.FORGE_MIN then
		ui.hint.Text = `Click your <font color="#A878FF">chips</font> to put them on a card`
	else
		ui.hint.Text = "Play without drawing to earn chips"
	end
end

-- The hand feels like real cards (the same spring hand as Called Bluff): fanned, each
-- card springs to its slot every frame; hover lifts, tilts towards the mouse and grows;
-- picked cards ride higher with a gold edge; drag a card sideways to reorder.
local SPACING_MAX = 66
local CARD_H = math.floor(CARD_W * 1.4)
local springs: { [number]: any } = {} -- card -> { x, y, rot, scale, hover }
local order: { number } = {} -- cards left to right as you arranged them
local pressing = nil -- { card, start, fromX, moved }

local function spacing(n: number): number
	return if n <= 1 then 0 else math.min(SPACING_MAX, 520 / (n - 1))
end

local function rest(i: number, n: number): (number, number, number)
	local d = i - (n + 1) / 2
	return d * spacing(n), d * d * 3 - 18, d * 4
end

local function mouse(): Vector2
	return UserInputService:GetMouseLocation()
end

local function handScale(): number
	return ui.handScale and ui.handScale.Scale or 1
end

-- Picked / playable / modifier looks (positions are left to the springs).
local function layoutHand()
	local n = #order
	ui.hand.Size = UDim2.fromOffset((n - 1) * spacing(n) + CARD_W + 60, CARD_H + 70)
	for _, card in order do
		local view = cardViews[card]
		if view then
			local picked = table.find(selected, card)
			local badge = view:FindFirstChild("Order")
			badge.Visible = picked ~= nil and #selected > 1
			badge.Text = tostring(picked or "")
			view.Dim.Visible = myTurn() and not picked and not playable(card)
			local sp = springs[card]
			local mod = if sp and sp.reveal and not sp.reveal.flashed then nil else modOf(card)
			view.Holo.Visible = mod == "holo"
			view.Tag.Visible = mod ~= nil
			view.Tag.Text = if mod == "holo" then "HOLO ×1.5" elseif mod == "foil" then "FOIL +10" else ""
			local edge = view.Edge
			local chipsUp = ui.stack.picked >= HotStreak.FORGE_MIN and mod == nil
			if chipsUp and hovered == card then
				edge.Color, edge.Thickness = Color3.new(1, 1, 1), 4
			elseif chipsUp then
				edge.Color, edge.Thickness = PURPLE, 3
			elseif picked then
				edge.Color, edge.Thickness = GOLD, 3
			elseif mod == "foil" then
				edge.Color, edge.Thickness = Color3.fromRGB(255, 214, 90), 4
			else
				edge.Color, edge.Thickness = Color3.fromRGB(214, 208, 196), 1
			end
		end
	end
end

local function toggle(card: number)
	if not myTurn() then
		return
	end
	local at = table.find(selected, card)
	if at then
		table.remove(selected, at)
	else
		-- A different rank starts a new pick.
		if #selected > 0 and HotStreak.rankOf(selected[1]) ~= HotStreak.rankOf(card) then
			selected = {}
		end
		table.insert(selected, card)
	end
	if #selected == 0 or HotStreak.rankOf(selected[1]) ~= HotStreak.WILD_RANK then
		chosenSuit = nil
	end
	local tick = Instance.new("Sound")
	tick.SoundId = "rbxasset://sounds/clickfast.wav"
	tick.Volume = 0.3
	tick.PlaybackSpeed = if at then 0.85 else 1.15
	SoundService:PlayLocalSound(tick)
	layoutHand()
	refreshControls()
end

local function sortOrder()
	table.sort(order, function(a, b)
		local ra, rb = HotStreak.rankOf(a), HotStreak.rankOf(b)
		if ra ~= rb then
			return ra < rb
		end
		return a < b
	end)
end

-- Springs every card towards its slot each frame.
local function stepHand(dt: number)
	local n = #order
	if n == 0 then
		return
	end
	local m = mouse()
	if pressing and not pressing.moved and math.abs(m.X - pressing.start.X) > 8 then
		pressing.moved = true
	end
	local dragged = pressing and pressing.moved and pressing.card
	if dragged then
		local x = pressing.fromX + (m.X - pressing.start.X) / handScale()
		local slot = math.clamp(math.floor(x / math.max(spacing(n), 1) + (n + 1) / 2 + 0.5), 1, n)
		local at = table.find(order, dragged)
		if at and at ~= slot then
			table.remove(order, at)
			table.insert(order, slot, dragged)
		end
	end
	local k = 1 - math.exp(-dt * 16)
	for i, card in order do
		local sp = springs[card]
		local view = cardViews[card]
		if sp and view then
			local tx, ty, tr = rest(i, n)
			local targetScale = 1
			local width = 1
			if sp.reveal then
				local lift
				lift, targetScale, width = stepReveal(card, sp, view)
				ty += lift
				tr = 0
				view.Size = UDim2.fromOffset(math.floor(CARD_W * width + 0.5), CARD_H)
			elseif card == dragged then
				tx = pressing.fromX + (m.X - pressing.start.X) / handScale()
				ty, tr, targetScale = -70, 0, 1.12
			else
				if table.find(selected, card) then
					ty -= 44
					targetScale = 1.05
				end
				if sp.hover then
					ty -= 22
					targetScale += 0.06
					-- Tilt towards the mouse, like picking up a real card.
					local centre = view.AbsolutePosition.X + view.AbsoluteSize.X / 2
					tr = math.clamp((m.X - centre) / CARD_W * 9, -9, 9)
				end
			end
			if
				math.abs(tx - sp.x) > 0.3
				or math.abs(ty - sp.y) > 0.3
				or math.abs(tr - sp.rot) > 0.05
				or math.abs(targetScale - sp.scale.Scale) > 0.002
			then
				sp.x += (tx - sp.x) * k
				sp.y += (ty - sp.y) * k
				sp.rot += (tr - sp.rot) * k
				sp.scale.Scale += (targetScale - sp.scale.Scale) * k
				view.Position = UDim2.new(0.5, math.floor(sp.x + 0.5), 1, math.floor(sp.y + 0.5))
				view.Rotation = sp.rot
			end
			local z = if sp.reveal then 70 elseif card == dragged then 60 elseif sp.hover then 40 else 10 + i
			if view.ZIndex ~= z then
				view.ZIndex = z
			end
		end
	end
end

local function buildHand()
	local hand = (current and current.hand) or {}
	local keep = {}
	for _, card in hand do
		keep[card] = true
		if not cardViews[card] then
			local scale = Instance.new("UIScale")
			local view = Create("TextButton", {
				Name = "Card",
				Text = "",
				AutoButtonColor = false,
				AnchorPoint = Vector2.new(0.5, 1),
				Size = UDim2.fromOffset(CARD_W, CARD_H),
				Position = UDim2.new(0.5, 0, 1, 260),
				Parent = ui.hand,
				Children = {
					scale,
					Create("UICorner", { CornerRadius = UDim.new(0.1, 0) }),
					-- One edge that shows the card's state (one UIStroke per object).
					Create("UIStroke", {
						Name = "Edge",
						Color = Color3.fromRGB(200, 192, 176),
						Thickness = 1,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
					Create("Frame", {
						Name = "Dim",
						BackgroundColor3 = Color3.new(0, 0, 0),
						BackgroundTransparency = 0.55,
						Size = UDim2.fromScale(1, 1),
						Visible = false,
						ZIndex = 8,
						Children = { Create("UICorner", { CornerRadius = UDim.new(0.1, 0) }) },
					}),
					Create("Frame", {
						Name = "Holo",
						BackgroundColor3 = Color3.new(1, 1, 1),
						BackgroundTransparency = 0.45,
						Size = UDim2.fromScale(1, 1),
						Visible = false,
						ZIndex = 6,
						Children = {
							Create("UICorner", { CornerRadius = UDim.new(0.1, 0) }),
							Create("UIGradient", { Name = "Sheen", Color = HOLO_COLORS, Rotation = 35 }),
						},
					}),
					Create("TextLabel", {
						Name = "Tag",
						AnchorPoint = Vector2.new(0.5, 1),
						Position = UDim2.new(0.5, 0, 1, -4),
						Size = UDim2.new(1, -8, 0, 16),
						BackgroundColor3 = Color3.fromRGB(20, 16, 28),
						BackgroundTransparency = 0.15,
						TextColor3 = Color3.fromRGB(255, 230, 140),
						FontFace = Theme.Font.BodyStrong,
						TextSize = 11,
						Visible = false,
						ZIndex = 9,
						Children = { Create("UICorner", { CornerRadius = UDim.new(0, 4) }) },
					}),
					Create("TextLabel", {
						Name = "Order",
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.new(0.5, 0, 0, -2),
						Size = UDim2.fromOffset(22, 22),
						BackgroundColor3 = GOLD,
						TextColor3 = Theme.Color.TextOnGold,
						FontFace = Theme.Font.BodyStrong,
						TextSize = 13,
						Visible = false,
						ZIndex = 9,
						Children = { Style.corner(Theme.Radius.Pill) },
					}),
					-- The back, shown while the card spins during a reveal.
					Create("Frame", {
						Name = "Back",
						Size = UDim2.fromScale(1, 1),
						Visible = false,
						ZIndex = 15,
					}),
					-- A soft shadow under the card.
					Create("Frame", {
						Name = "Shadow",
						BackgroundColor3 = Color3.new(0, 0, 0),
						BackgroundTransparency = 0.6,
						Position = UDim2.fromOffset(5, 8),
						Size = UDim2.fromScale(1, 1),
						ZIndex = -1,
						Children = { Create("UICorner", { CornerRadius = UDim.new(0.1, 0) }) },
					}),
				},
			})
			PlayingCard.standard(view, card)
			PlayingCard.back(view.Back)
			local sp = { x = 0, y = 260 + #order * 40, rot = 0, scale = scale, hover = false }
			springs[card] = sp
			table.insert(order, card)
			view.MouseEnter:Connect(function()
				sp.hover = true
				hovered = card
				if ui.stack.picked > 0 then
					layoutHand()
				end
			end)
			view.MouseLeave:Connect(function()
				sp.hover = false
				if hovered == card then
					hovered = nil
					if ui.stack.picked > 0 then
						layoutHand()
					end
				end
			end)
			view.InputBegan:Connect(function(input)
				if
					input.UserInputType == Enum.UserInputType.MouseButton1
					or input.UserInputType == Enum.UserInputType.Touch
				then
					pressing = { card = card, start = mouse(), fromX = sp.x, moved = false }
				end
			end)
			cardViews[card] = view
		end
	end
	for card, view in cardViews do
		if not keep[card] then
			view:Destroy()
			cardViews[card] = nil
			springs[card] = nil
			local at = table.find(order, card)
			if at then
				table.remove(order, at)
			end
		end
	end
	for i = #selected, 1, -1 do
		if not keep[selected[i]] then
			table.remove(selected, i)
		end
	end
	layoutHand()
end

-- A small "glass" panel: dark, slightly see-through, hairline edge.
local function glass(props)
	local frame = Create("Frame", props)
	frame.BackgroundColor3 = Color3.fromRGB(16, 14, 22)
	frame.BackgroundTransparency = 0.12
	Create("UICorner", { CornerRadius = UDim.new(0, 14), Parent = frame })
	Create("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.88, Thickness = 1, Parent = frame })
	return frame
end

local function build()
	local main = Layers.get().Main
	-- Top: one slim bar. [top card] ROUND n / 5 · whose turn · what matches, clock underneath.
	local banner = glass({
		Name = "StreakBanner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.fromOffset(0, 58),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Parent = main,
	})
	Create("UIPadding", {
		PaddingLeft = UDim.new(0, 8),
		PaddingRight = UDim.new(0, 18),
		Parent = banner,
	})
	Style.list(
		Enum.FillDirection.Horizontal,
		12,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	).Parent =
		banner
	Layers.applyScale(banner)
	local topCard = Create("Frame", { Size = UDim2.fromOffset(32, 45), LayoutOrder = 1, Parent = banner })
	local words = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 48),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Children = { Style.list(Enum.FillDirection.Vertical, 1, Enum.HorizontalAlignment.Left) },
		Parent = banner,
	})
	local title = Create("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 16),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 12,
		TextColor3 = GOLD,
		Text = "",
		LayoutOrder = 1,
		Parent = words,
	})
	local line = Create("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = HEAVY,
		TextSize = 20,
		TextColor3 = Theme.Color.Text,
		Text = "",
		LayoutOrder = 2,
		Parent = words,
	})
	Create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.85,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(1, 30),
		LayoutOrder = 3,
		Parent = banner,
	})
	local ruleText = Create("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 15,
		TextColor3 = Theme.Color.TextMuted,
		RichText = true,
		Text = "",
		LayoutOrder = 4,
		Parent = banner,
	})
	local tagIn = Button.new({ text = "Tag in", variant = "primary", icon = "users", layoutOrder = 5 })
	tagIn.Instance.Parent = banner
	tagIn.Activated:Connect(function()
		invoke("Streak_TagIn")
	end)
	-- The turn clock: a thin line under whose turn it is.
	local barBack = Create("Frame", {
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.88,
		BorderSizePixel = 0,
		Size = UDim2.fromOffset(150, 3),
		LayoutOrder = 3,
		Children = { Style.corner(Theme.Radius.Pill) },
		Parent = words,
	})
	local bar = Create("Frame", {
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
		Children = { Style.corner(Theme.Radius.Pill) },
		Parent = barBack,
	})

	-- Bottom dock: [chips] [hand] [moves], centred as one piece.
	local dock = Create("Frame", {
		Name = "StreakDock",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(0, CARD_H + 80),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				14,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Bottom
			),
		},
		Parent = main,
	})
	local dockScale = Layers.applyScale(dock)
	local stack = ChipStack.new(HotStreak.FORGE_MAX, function()
		layoutHand()
		refreshControls()
	end)
	stack.Instance.LayoutOrder = 0
	stack.Instance.Parent = dock
	local hand = Create("Frame", {
		Name = "StreakHand",
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Size = UDim2.fromOffset(CARD_W, CARD_H + 80),
		Parent = dock,
	})
	-- One line of help, floating above the hand.
	local hint = Create("TextLabel", {
		Name = "Hint",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -6),
		Size = UDim2.fromOffset(0, 28),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(16, 14, 22),
		BackgroundTransparency = 0.2,
		TextColor3 = Theme.Color.Text,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 14,
		RichText = true,
		Text = "",
		Children = { Style.corner(Theme.Radius.Pill), Style.padding(0, 14, 0, 14) },
		Parent = hand,
	})
	local panel = glass({
		Name = "Moves",
		Size = UDim2.fromOffset(196, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Parent = dock,
	})
	Style.padding(10, 10, 10, 10).Parent = panel
	Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center).Parent = panel
	-- Your numbers in one strip: score (gold), chips (purple), streak (fire).
	local stats = Create("Frame", {
		Name = "Stats",
		BackgroundColor3 = Color3.fromRGB(8, 7, 12),
		BackgroundTransparency = 0.3,
		Size = UDim2.new(1, 0, 0, 48),
		LayoutOrder = 0,
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(0, 10) }),
			Style.list(Enum.FillDirection.Horizontal, 0, Enum.HorizontalAlignment.Center),
		},
		Parent = panel,
	})
	local function stat(name: string, color: Color3, order: number)
		local value = Create("TextLabel", {
			Name = "Value",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 26),
			Text = "0",
			TextScaled = true,
			FontFace = HEAVY,
			TextColor3 = color,
		})
		Create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1 / 3, 0, 1, 0),
			LayoutOrder = order,
			Children = {
				Style.padding(5, 4, 3, 4),
				Style.list(Enum.FillDirection.Vertical, 1, Enum.HorizontalAlignment.Center),
				value,
				Create("TextLabel", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 11),
					Text = name,
					TextSize = 10,
					FontFace = Theme.Font.BodyStrong,
					TextColor3 = color,
					TextTransparency = 0.25,
					LayoutOrder = 2,
				}),
				Create("UIScale", { Name = "Pop" }),
			},
			Parent = stats,
		})
		return value
	end
	local scoreValue = stat("SCORE", GOLD, 1)
	local chipsValue = stat("CHIPS", PURPLE, 2)
	local streakValue = stat("STREAK", FIRE, 3)
	local suits = Create("Frame", {
		Name = "Suits",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 38),
		LayoutOrder = 1,
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center) },
		Parent = panel,
	})
	local suitButtons = {}
	for i, symbol in SUITS do
		local b = Create("TextButton", {
			Text = symbol,
			TextSize = 22,
			FontFace = HEAVY,
			TextColor3 = if i == 2 or i == 3 then Color3.fromRGB(226, 46, 70) else Color3.fromRGB(26, 24, 34),
			BackgroundColor3 = Color3.fromRGB(252, 250, 246),
			AutoButtonColor = false,
			Size = UDim2.fromOffset(38, 38),
			LayoutOrder = i,
			Children = {
				Create("UICorner", { CornerRadius = UDim.new(0, 8) }),
				Create(
					"UIStroke",
					{
						Name = "Edge",
						Color = GOLD,
						Thickness = 0,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}
				),
			},
			Parent = suits,
		})
		b.Activated:Connect(function()
			chosenSuit = i - 1
			refreshControls()
		end)
		suitButtons[i] = b
	end
	local play = Button.new({ text = "Play", variant = "primary", size = "large", layoutOrder = 2 })
	play.Instance.Size = UDim2.new(1, 0, 0, play.Instance.Size.Y.Offset)
	play.Instance.Parent = panel
	local draw = Button.new({ text = "Draw a card", variant = "secondary", layoutOrder = 3 })
	draw.Instance.Size = UDim2.new(1, 0, 0, draw.Instance.Size.Y.Offset)
	draw.Instance.Parent = panel
	-- Small links: Sort · Tag out.
	local links = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 4,
		Children = { Style.list(Enum.FillDirection.Horizontal, 14, Enum.HorizontalAlignment.Center) },
		Parent = panel,
	})
	local function link(text: string, order: number): TextButton
		return Create("TextButton", {
			Text = text,
			BackgroundTransparency = 1,
			TextColor3 = Theme.Color.TextMuted,
			FontFace = Theme.Font.BodyStrong,
			TextSize = 13,
			Size = UDim2.fromOffset(0, 18),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = order,
			Parent = links,
		})
	end
	local sort = link("Sort", 1)
	sort.Activated:Connect(function()
		sortOrder()
	end)
	local tagOut = link("Tag out", 2)
	local armed = false
	tagOut.Activated:Connect(function()
		if armed then
			invoke("Streak_TagOut")
			return
		end
		armed = true
		tagOut.Text = "Click again to tag out"
		tagOut.TextColor3 = Theme.Color.Danger
		task.delay(2.5, function()
			armed = false
			tagOut.Text = "Tag out"
			tagOut.TextColor3 = Theme.Color.TextMuted
		end)
	end)

	play.Activated:Connect(function()
		if sending or not myTurn() or #selected == 0 then
			return
		end
		sending = true
		refreshControls()
		local wild = HotStreak.rankOf(selected[1]) == HotStreak.WILD_RANK
		local ok = invoke("Streak_Act", {
			kind = "play",
			cards = table.clone(selected),
			suit = if wild then chosenSuit else nil,
			turn = current.turnId,
		})
		sending = false
		if ok then
			selected = {}
			chosenSuit = nil
		end
		refreshControls()
	end)
	draw.Activated:Connect(function()
		if sending or not myTurn() then
			return
		end
		sending = true
		refreshControls()
		invoke("Streak_Act", { kind = "draw", turn = current.turnId })
		sending = false
		selected = {}
		chosenSuit = nil
		refreshControls()
	end)

	-- Score show, centre of the table.
	local show = Create("Frame", {
		Name = "StreakShow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(600, 200),
		Visible = false,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 0, Enum.HorizontalAlignment.Center),
			Create("UIScale", { Name = "Pop" }),
		},
		Parent = main,
	})
	Layers.applyScale(show)
	local function big(name, size, order, color)
		return Create("TextLabel", {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(600, size),
			LayoutOrder = order,
			TextScaled = true,
			FontFace = HEAVY,
			TextColor3 = color,
			Text = "",
			Children = { Create("UIStroke", { Color = Color3.fromRGB(14, 8, 22), Thickness = 3 }) },
			Parent = show,
		})
	end
	local showName = big("Name", 24, 1, Theme.Color.Text)
	local showMath = big("Math", 24, 2, Theme.Color.GoldSoft)
	local showScore = big("Score", 66, 3, GOLD)
	local showExtra = big("Extra", 24, 4, PURPLE)

	ui = {
		main = main,
		banner = banner,
		title = title,
		line = line,
		topCard = topCard,
		ruleText = ruleText,
		bar = bar,
		tagIn = tagIn,
		dock = dock,
		hand = hand,
		hint = hint,
		suits = suits,
		suitButtons = suitButtons,
		play = play,
		draw = draw,
		show = show,
		showName = showName,
		showMath = showMath,
		showScore = showScore,
		showExtra = showExtra,
		stack = stack,
		handScale = dockScale,
		scoreValue = scoreValue,
		chipsValue = chipsValue,
		streakValue = streakValue,
	}
	RunService.RenderStepped:Connect(function(dt)
		if dock.Visible then
			stepHand(dt)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if
			pressing
			and (
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			)
		then
			local p = pressing
			pressing = nil
			if not p.moved then
				if stack.picked > 0 then
					forgeCard(p.card)
				else
					toggle(p.card)
				end
			end
		end
	end)
	-- The holo sheen drifts across modified cards.
	RunService.RenderStepped:Connect(function()
		if not dock.Visible then
			return
		end
		local t = os.clock()
		for _, view in cardViews do
			if view.Holo.Visible then
				view.Holo.Sheen.Offset = Vector2.new(math.sin(t * 1.6) * 0.5, 0)
				view.Holo.Sheen.Rotation = 35 + math.sin(t * 0.9) * 20
			end
		end
	end)
	RunService.RenderStepped:Connect(function()
		if not (current and current.active and banner.Visible) then
			return
		end
		local left = math.max(0, (current.deadline or 0) - Workspace:GetServerTimeNow())
		local total = if current.turn == current.you then 20 else 3
		bar.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
		bar.BackgroundColor3 = if current.turn == current.you and left < 6 then Theme.Color.Danger else GOLD
	end)
end

---------------------------------------------------------------- forging a card

-- The reveal: the card jumps up, spins round fast (back, face, back...), a white flash,
-- and the modifier's name pops over it. Done in about a second and a half.
local function reveal(card: number, mod: string)
	local sp = springs[card]
	local view = cardViews[card]
	if not (sp and view) then
		return
	end
	sp.reveal = { start = os.clock(), mod = mod, flashed = false }
	sound(1.4, 0.4, "rbxasset://sounds/swoosh.wav")
end

-- Called from stepHand while a card is revealing. Returns the lift, scale and width
-- factor for the card.
local SPIN_TIME = 0.75
local HOLD_TIME = 1.25
function stepReveal(_card: number, sp, view): (number, number, number)
	local r = sp.reveal
	local t = os.clock() - r.start
	if t < SPIN_TIME then
		-- Fast at first, slowing to land face up: 5 half turns.
		local a = 1 - (1 - t / SPIN_TIME) ^ 3
		local angle = a * math.pi * 5
		local c = math.cos(angle)
		view.Back.Visible = c < 0
		return -110, 1.3, math.max(math.abs(c), 0.04)
	end
	view.Back.Visible = false
	if not r.flashed then
		r.flashed = true
		local info = HotStreak.MODS[r.mod]
		local color = if r.mod == "holo" then Color3.fromRGB(150, 210, 255) else Color3.fromRGB(255, 214, 90)
		-- Flash on the card and a quick flash over the whole screen.
		local flash = Create("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			Size = UDim2.fromScale(1, 1),
			ZIndex = 20,
			Children = { Create("UICorner", { CornerRadius = UDim.new(0.1, 0) }) },
			Parent = view,
		})
		TweenService:Create(flash, TweenInfo.new(0.45), { BackgroundTransparency = 1 }):Play()
		local screen = Create("Frame", {
			BackgroundColor3 = color,
			BackgroundTransparency = 0.55,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 90,
			Parent = ui.main,
		})
		TweenService:Create(screen, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		-- The name, over the card.
		local tag = Create("TextLabel", {
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 0, -8),
			Size = UDim2.fromOffset(220, 30),
			BackgroundTransparency = 1,
			Text = `{string.upper(info.name)}  {if r.mod == "holo" then "×1.5" else "+10"}`,
			TextScaled = true,
			FontFace = HEAVY,
			TextColor3 = color,
			ZIndex = 30,
			Children = {
				Create("UIStroke", { Color = Color3.fromRGB(14, 8, 22), Thickness = 3 }),
				Create("UIScale", { Name = "Pop", Scale = 2.2 }),
			},
			Parent = view,
		})
		TweenService
			:Create(
				tag.Pop,
				TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			:Play()
		task.delay(1.0, function()
			TweenService:Create(tag, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
			TweenService:Create(tag.UIStroke, TweenInfo.new(0.25), { Transparency = 1 }):Play()
			task.wait(0.3)
			tag:Destroy()
			flash:Destroy()
			screen:Destroy()
		end)
		sound(if r.mod == "holo" then 1.3 else 1.0, 0.7, "rbxasset://sounds/electronicpingshort.wav")
		RoomCamera.kick(if r.mod == "holo" then 0.5 else 0.25, 0.35)
		layoutHand()
	end
	if t > SPIN_TIME + HOLD_TIME then
		sp.reveal = nil
		layoutHand()
		return 0, 1, 1
	end
	return -110, 1.3, 1
end

-- You picked chips and clicked a card: put them on it.
function forgeCard(card: number)
	local stack = ui.stack
	local n = stack.picked
	if forging then
		return
	end
	if n < HotStreak.FORGE_MIN then
		Toast.show(`Pick at least {HotStreak.FORGE_MIN} chips to put on a card.`, "info", 3)
		return
	end
	if modOf(card) then
		Toast.show("That card already has a modifier.", "info", 3)
		return
	end
	forging = true
	local ok, result = pcall(NetClient.invoke, "Streak_Forge", { card = card, chips = n })
	forging = false
	if ok and type(result) == "table" and result.ok then
		stack:clearPick()
		reveal(card, result.mod)
	else
		Toast.show(
			if ok
					and type(result) == "table"
					and result.message
				then result.message
				else "Couldn't forge that card.",
			"error",
			3
		)
	end
end

-- Someone else forged a card: a short line for the table.
function HotStreakHud.onForged(data)
	if type(data) ~= "table" or (current and data.by == current.you) then
		return
	end
	local info = HotStreak.MODS[data.mod]
	if info then
		Toast.show(`{data.name} put {data.chips} chips on a card: {info.name}!`, "info", 3)
	end
end

local function setSeatRow(visible: boolean)
	local seatRow = ui.main:FindFirstChild("SeatRow")
	if seatRow then
		seatRow.Visible = visible
	end
end

function HotStreakHud.render(state)
	if not ui then
		build()
	end
	local wasActive = current and current.active
	current = state
	local active = state and state.active == true
	if active then
		setSeatRow(false)
	elseif wasActive then
		setSeatRow(true)
	end
	ui.banner.Visible = active
	local playing = active and state.you ~= nil
	ui.dock.Visible = playing
	if not active then
		selected = {}
		chosenSuit = nil
		buildHand()
		return
	end
	local me = Players.LocalPlayer
	local spot = me:GetAttribute("HR_Spot")
	local atTable = type(spot) == "string" and string.sub(spot, 1, 6) == "table:"
	local botSpot = false
	for _, p in state.players do
		if p.bot then
			botSpot = true
		end
	end
	ui.tagIn.Instance.Visible = state.you == nil and atTable and botSpot and state.phase ~= "over"
	ui.title.Text = if state.tiebreak and state.round > state.rounds
		then "TIEBREAKER ROUND"
		else `ROUND {state.round} OF {state.rounds}`
	if ui.shownTop ~= state.top and state.top then
		ui.shownTop = state.top
		ui.topCard:ClearAllChildren()
		PlayingCard.standard(ui.topCard, state.top)
	end
	local suitWord = HotStreak.SUIT_NAMES[state.suit + 1]
	local rank = HotStreak.label(state.top or 2)
	local mine = state.turn == state.you and state.phase == "play"
	local anyPlay = false
	if mine then
		for _, card in state.hand or {} do
			if playable(card) then
				anyPlay = true
			end
		end
	end
	ui.ruleText.Text = if mine and not anyPlay
		then `<font color="#FF8426">Nothing matches · draw a card</font>`
		else `Match <font color="#FFFFFF">{SUITS[state.suit + 1]} {suitWord}</font> or a <font color="#FFFFFF">{rank}</font>  ·  8s are wild`
	local turnPlayer = state.players[state.turn]
	if state.phase == "over" then
		local w = state.winner and state.players[state.winner]
		ui.line.Text = if w
			then `{if state.winner == state.you then "You win" else w.name .. " wins"} with {w.score} points!`
			else "Match over"
	elseif state.phase == "roundEnd" then
		local w = state.roundWinner and state.players[state.roundWinner]
		ui.line.Text = if w then `{w.name} went out! Next round soon…` else "Next round soon…"
	elseif state.turn == state.you then
		ui.line.Text = "Your turn"
	else
		ui.line.Text = `{turnPlayer and turnPlayer.name or "?"}'s turn`
	end
	if playing then
		local myRow = state.players[state.you]
		local chips = myRow.chips
		ui.stack:setCount(chips)
		local function setStat(label: TextLabel, value: number)
			local text = tostring(value)
			if label.Text ~= text then
				label.Text = text
				local pop = (label.Parent :: Instance):FindFirstChild("Pop") :: UIScale
				pop.Scale = 1.25
				TweenService:Create(
					pop,
					TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = 1 }
				):Play()
			end
		end
		setStat(ui.scoreValue, myRow.score)
		setStat(ui.chipsValue, chips)
		setStat(ui.streakValue, myRow.streak)
	end
	buildHand()
	refreshControls()
end

local function pop(object: GuiObject)
	local scale = object:FindFirstChild("Pop") or object:FindFirstChildOfClass("UIScale")
	if scale then
		scale.Scale = 1.6
		TweenService
			:Create(
				scale,
				TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			:Play()
	end
end

local showToken = 0

-- One play or draw, for everyone: the score show in the middle of the screen.
-- End of a round (and of the match): who went out, everyone's change and new total.
local function showRound(data)
	local results = data.roundResults
	if type(results) ~= "table" or not current then
		return
	end
	local over = data.matchOver
	local panel = Create("Frame", {
		Name = "RoundResults",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(420, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.04,
		ZIndex = 70,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(GOLD, 1.5, 0.2),
			Style.padding(18, 22, 18, 22),
			Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center),
			Create("UIScale", { Name = "Pop", Scale = 0.6 }),
		},
		Parent = ui.main,
	})
	Layers.applyScale(panel)
	local round = current.round
	local heading = if over
		then "MATCH OVER"
		elseif current.tiebreak and round >= current.rounds then "TIED! TIEBREAKER NEXT"
		else `ROUND {round} / {current.rounds} COMPLETE`
	Style.text("Title", heading, { LayoutOrder = 1, TextColor3 = GOLD, ZIndex = 71 }).Parent = panel
	local outName = if data.by == current.you then "You" else data.name
	Style.text("BodyStrong", `{outName} went out first!`, { LayoutOrder = 2, ZIndex = 71 }).Parent = panel
	-- Players by total, best first.
	local list = {}
	for i, p in current.players do
		table.insert(list, { i = i, p = p })
	end
	table.sort(list, function(a, b)
		return a.p.score > b.p.score
	end)
	for rank, entry in list do
		local change = results[entry.i] or 0
		local row = Create("Frame", {
			BackgroundColor3 = if entry.i == current.you
				then Color3.fromRGB(40, 30, 60)
				else Color3.fromRGB(24, 20, 32),
			Size = UDim2.new(1, 0, 0, 30),
			LayoutOrder = 10 + rank,
			ZIndex = 71,
			Children = { Style.corner(8), Style.padding(0, 10, 0, 10) },
			Parent = panel,
		})
		local function cell(text, x, align, color)
			Create("TextLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromScale(x, 0),
				Size = UDim2.fromScale(0.34, 1),
				Text = text,
				TextXAlignment = align,
				TextColor3 = color,
				FontFace = Theme.Font.BodyStrong,
				TextSize = 15,
				ZIndex = 72,
				Parent = row,
			})
		end
		local name = if entry.i == current.you then "You" else entry.p.name
		cell(`{rank}. {name}`, 0, Enum.TextXAlignment.Left, Theme.Color.Text)
		cell(
			if change >= 0 then `+{change}` else tostring(change),
			0.4,
			Enum.TextXAlignment.Center,
			if change > 0
				then Color3.fromRGB(120, 230, 140)
				elseif change < 0 then Theme.Color.Danger
				else Theme.Color.TextMuted
		)
		cell(tostring(entry.p.score), 0.66, Enum.TextXAlignment.Right, GOLD)
	end
	if over then
		local w = current.winner and current.players[current.winner]
		if w then
			Style.text(
				"Title",
				`{if current.winner == current.you then "YOU WIN!" else w.name .. " wins!"}`,
				{ LayoutOrder = 99, TextColor3 = GOLD, ZIndex = 71 }
			).Parent =
				panel
		end
	else
		Style.text(
			"Meta",
			"Streaks and chips reset. Scores carry on.",
			{ LayoutOrder = 99, TextColor3 = Theme.Color.TextMuted, ZIndex = 71 }
		).Parent =
			panel
	end
	TweenService
		:Create(
			panel.Pop,
			TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		:Play()
	task.delay(if over then 7 else 5, function()
		TweenService:Create(panel.Pop, TweenInfo.new(0.2), { Scale = 0.6 }):Play()
		task.wait(0.2)
		panel:Destroy()
	end)
end

-- One play, for everyone: the score show in the middle of the screen. Each step on its
-- own beat: the combination, the base counting up, each modifier, the multiplier, the
-- score, then chips and streak.
function HotStreakHud.onPlayed(data)
	if not ui then
		build()
	end
	if data.kind ~= "play" or type(data.cards) ~= "table" or #data.cards == 0 then
		return
	end
	showToken += 1
	local token = showToken
	local show = ui.show
	local mine = current and data.by == current.you
	show.Visible = true
	ui.showName.Text = `{if mine then "You" else data.name}: {data.combo or comboName(data.cards)}`
	ui.showMath.Text = ""
	ui.showScore.Text = ""
	ui.showExtra.Text = ""
	for _, label in { ui.showName, ui.showMath, ui.showScore, ui.showExtra } do
		label.TextTransparency = 0
		label.UIStroke.Transparency = 0
	end
	pop(show)
	task.spawn(function()
		local mods = data.mods or {}
		local foil = 0
		for _, mod in mods do
			if mod == "foil" then
				foil += 10
			end
		end
		local setBase = data.base - foil
		local function alive()
			return showToken == token
		end
		task.wait(0.25)
		for i = 1, 8 do
			if not alive() then
				return
			end
			ui.showMath.Text = `{math.floor(setBase * i / 8)} base`
			task.wait(0.03)
		end
		local base, mult = setBase, 1
		for _, mod in mods do
			task.wait(0.3)
			if not alive() then
				return
			end
			if mod == "foil" then
				base += 10
				ui.showMath.Text = `{base} base  ✦ GOLD FOIL +10`
			else
				mult *= 1.5
				ui.showMath.Text = `{base} base × {mult}  ✦ HOLO ×1.5`
				RoomCamera.kick(0.35, 0.3)
			end
			pop(ui.showMath)
		end
		task.wait(0.3)
		if not alive() then
			return
		end
		ui.showMath.Text = `{data.base} base × {data.mult}`
		ui.showScore.Text = `+{data.score}`
		local scale = Create("UIScale", { Scale = 2.2, Parent = ui.showScore })
		TweenService
			:Create(
				scale,
				TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			:Play()
		task.delay(0.3, function()
			scale:Destroy()
		end)
		local bonus = HotStreak.streakBonus(data.streak)
		local extra = `+{data.chips} chip{if data.chips == 1 then "" else "s"}`
		if bonus > 0 then
			extra ..= ` (streak +{bonus})`
		end
		if data.streak >= 2 then
			extra ..= `   🔥 {data.streak}`
		end
		ui.showExtra.Text = extra
		task.wait(1.3)
		if not alive() then
			return
		end
		local fade = TweenInfo.new(0.3)
		for _, label in { ui.showName, ui.showMath, ui.showScore, ui.showExtra } do
			TweenService:Create(label, fade, { TextTransparency = 1 }):Play()
			TweenService:Create(label.UIStroke, fade, { Transparency = 1 }):Play()
		end
		task.wait(0.32)
		if showToken == token then
			show.Visible = false
		end
		if data.roundOver then
			showRound(data)
		end
	end)
end

return HotStreakHud
