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
--   chip stack (bottom left): ChipStack component, your match chips. Press it and drag
--                        up to lift chips (higher = more), drop them on a card in your
--                        hand to forge it: a crate strip rolls and lands on its modifier
--                        (Holo x1.5 rare, Gold Foil +10 common; odds shown while dragging)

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
local SUITS = { "♠", "♥", "♦", "♣" }
local CARD_W = 78

local ui = nil
local current = nil
local selected: { number } = {}
local chosenSuit: number? = nil
local cardViews: { [number]: Frame } = {}
local sending = false
local hovered: number? = nil -- hand card under the mouse
local drag = nil -- { startY, count } while lifting chips
local forging = false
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
	for i, b in ui.suitButtons do
		b.BackgroundColor3 = if chosenSuit == i - 1 then GOLD else Theme.Color.Card
	end
	local problem = if #selected == 0 then "Pick cards" else canPlay(selected)
	if wild and chosenSuit == nil then
		problem = "Pick a suit"
	end
	ui.play:setDisabled(not mine or problem ~= nil or sending)
	ui.play:setText(if #selected > 0 and problem == nil then `Play {comboName(selected)}` else "Play")
	ui.draw:setDisabled(not mine or sending)
	ui.hint.Text = if not mine
		then "Drag chips from your stack onto a card to forge it."
		elseif #selected > 0 and problem then problem
		elseif #selected == 0 then "Click matching cards, then Play."
		else "Play to keep your streak going."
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
			local mod = modOf(card)
			view.Holo.Visible = mod == "holo"
			view.Tag.Visible = mod ~= nil
			view.Tag.Text = if mod == "holo" then "HOLO ×1.5" elseif mod == "foil" then "FOIL +10" else ""
			local edge = view.Edge
			if drag ~= nil and hovered == card then
				edge.Color, edge.Thickness = Color3.fromRGB(120, 220, 255), 4
			elseif picked then
				edge.Color, edge.Thickness = GOLD, 3
			elseif mod == "foil" then
				edge.Color, edge.Thickness = Color3.fromRGB(255, 214, 90), 4
			else
				edge.Color, edge.Thickness = Color3.fromRGB(200, 192, 176), 1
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
			if card == dragged then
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
			local z = if card == dragged then 60 elseif sp.hover then 40 else 10 + i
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
			local sp = { x = 0, y = 260 + #order * 40, rot = 0, scale = scale, hover = false }
			springs[card] = sp
			table.insert(order, card)
			view.MouseEnter:Connect(function()
				sp.hover = true
				hovered = card
				if drag then
					layoutHand()
				end
			end)
			view.MouseLeave:Connect(function()
				sp.hover = false
				if hovered == card then
					hovered = nil
					if drag then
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

local function build()
	local main = Layers.get().Main
	local banner = Create("Frame", {
		Name = "StreakBanner",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.12,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 74),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(GOLD, 1, 0.5),
			Style.padding(8, 22, 10, 22),
			Style.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Center),
		},
		Parent = main,
	})
	Layers.applyScale(banner)
	local title = Style.text("Title", "", { LayoutOrder = 1, TextColor3 = GOLD })
	title.Parent = banner
	local line = Style.text("BodyStrong", "", { LayoutOrder = 2 })
	line.Parent = banner
	-- What you can play: the top card and one plain sentence.
	local rule = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 46),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 3,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				10,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
		},
		Parent = banner,
	})
	local topCard = Create("Frame", { Size = UDim2.fromOffset(32, 45), LayoutOrder = 1, Parent = rule })
	local ruleText = Style.text("Body", "", { LayoutOrder = 2 })
	ruleText.Parent = rule
	local barBack = Create("Frame", {
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(220, 4),
		LayoutOrder = 4,
		Children = { Style.corner(Theme.Radius.Pill) },
		Parent = banner,
	})
	local bar = Create("Frame", {
		BackgroundColor3 = GOLD,
		Size = UDim2.fromScale(1, 1),
		Children = { Style.corner(Theme.Radius.Pill) },
		Parent = barBack,
	})
	local tagIn = Button.new({ text = "Tag in", variant = "primary", icon = "users", layoutOrder = 5 })
	tagIn.Instance.Parent = banner
	tagIn.Activated:Connect(function()
		invoke("Streak_TagIn")
	end)

	-- Bottom dock: [hand] [Play / Draw panel], centred.
	local dock = Create("Frame", {
		Name = "StreakDock",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(0, math.floor(CARD_W * 1.4) + 70),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				16,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Bottom
			),
		},
		Parent = main,
	})
	local dockScale = Layers.applyScale(dock)
	local hand = Create("Frame", {
		Name = "StreakHand",
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Size = UDim2.fromOffset(CARD_W, math.floor(CARD_W * 1.4) + 70),
		Parent = dock,
	})
	local panel = Create("Frame", {
		Name = "Moves",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.1,
		Size = UDim2.fromOffset(200, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(GOLD, 1, 0.6),
			Style.padding(10, 10, 10, 10),
			Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center),
		},
		Parent = dock,
	})
	-- Your numbers: score (gold), chips (purple), streak (fire).
	local stats = Create("Frame", {
		Name = "Stats",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 46),
		LayoutOrder = 0,
		Children = { Style.list(Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center) },
		Parent = panel,
	})
	local function stat(name: string, color: Color3, order: number)
		local value = Create("TextLabel", {
			Name = "Value",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 24),
			Text = "0",
			TextScaled = true,
			FontFace = Font.fromName("Montserrat", Enum.FontWeight.Heavy),
			TextColor3 = color,
		})
		Create("Frame", {
			BackgroundColor3 = Color3.fromRGB(18, 15, 24),
			Size = UDim2.fromOffset(58, 46),
			LayoutOrder = order,
			Children = {
				Style.corner(8),
				Create("UIStroke", { Color = color, Thickness = 1, Transparency = 0.5 }),
				Style.padding(4, 4, 2, 4),
				Style.list(Enum.FillDirection.Vertical, 0, Enum.HorizontalAlignment.Center),
				value,
				Create("TextLabel", {
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 12),
					Text = name,
					TextSize = 10,
					FontFace = Theme.Font.BodyStrong,
					TextColor3 = color,
					LayoutOrder = 2,
				}),
				Create("UIScale", { Name = "Pop" }),
			},
			Parent = stats,
		})
		return value
	end
	local scoreValue = stat("SCORE", GOLD, 1)
	local chipsValue = stat("CHIPS", Color3.fromRGB(168, 120, 255), 2)
	local streakValue = stat("STREAK", FIRE, 3)
	local suits = Create("Frame", {
		Name = "Suits",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(180, 40),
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
			FontFace = Theme.Font.BodyStrong,
			TextColor3 = if i == 2 or i == 3 then Color3.fromRGB(214, 48, 64) else Color3.fromRGB(20, 18, 24),
			BackgroundColor3 = Theme.Color.Card,
			Size = UDim2.fromOffset(40, 40),
			LayoutOrder = i,
			Children = {
				Style.corner(8),
				Create("UIStroke", { Color = GOLD, Thickness = 1, Transparency = 0.5 }),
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
	local hint = Style.text("Meta", "", {
		LayoutOrder = 4,
		TextColor3 = Theme.Color.TextMuted,
		TextWrapped = true,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	hint.Parent = panel
	local tagOut = Create("TextButton", {
		Text = "Tag out",
		BackgroundTransparency = 1,
		TextColor3 = Theme.Color.TextMuted,
		FontFace = Theme.Font.Body,
		TextSize = 13,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 5,
		Parent = panel,
	})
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

	-- Score show, centre.
	local show = Create("Frame", {
		Name = "StreakShow",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(600, 220),
		Visible = false,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Center),
			Create("UIScale", { Name = "Pop" }),
		},
		Parent = main,
	})
	local function big(name, size, order, color)
		return Create("TextLabel", {
			Name = name,
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(600, size),
			LayoutOrder = order,
			TextScaled = true,
			FontFace = Font.fromName("Montserrat", Enum.FontWeight.Heavy),
			TextColor3 = color,
			Text = "",
			Children = { Create("UIStroke", { Color = Color3.fromRGB(20, 10, 28), Thickness = 4 }) },
			Parent = show,
		})
	end
	local showName = big("Name", 34, 1, Theme.Color.Text)
	local showMath = big("Math", 30, 2, Theme.Color.GoldSoft)
	local showScore = big("Score", 72, 3, GOLD)
	local showExtra = big("Extra", 28, 4, FIRE)

	local stack = ChipStack.new()
	stack.Instance.AnchorPoint = Vector2.new(0, 1)
	stack.Instance.Position = UDim2.new(0, 250, 1, -14)
	stack.Instance.Visible = false
	stack.Instance.Parent = main
	Layers.applyScale(stack.Instance)
	local dragTag = Create("TextLabel", {
		Name = "DragTag",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -6),
		Size = UDim2.fromOffset(0, 26),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.1,
		TextColor3 = Theme.Color.Text,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 14,
		RichText = true,
		Text = "",
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.stroke(GOLD, 1, 0.4),
			Style.padding(0, 10, 0, 10),
		},
		Parent = stack.Instance,
	})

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
		suits = suits,
		suitButtons = suitButtons,
		play = play,
		draw = draw,
		hint = hint,
		show = show,
		showName = showName,
		showMath = showMath,
		showScore = showScore,
		showExtra = showExtra,
		stack = stack,
		dragTag = dragTag,
		handScale = dockScale,
		scoreValue = scoreValue,
		chipsValue = chipsValue,
		streakValue = streakValue,
	}
	-- Sort lives at the bottom of the panel.
	local sort = Create("TextButton", {
		Text = "Sort cards",
		BackgroundTransparency = 1,
		TextColor3 = Theme.Color.GoldSoft,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 13,
		Size = UDim2.new(1, 0, 0, 18),
		LayoutOrder = 6,
		Parent = panel,
	})
	sort.Activated:Connect(function()
		sortOrder()
	end)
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
				toggle(p.card)
			end
		end
	end)
	HotStreakHud.wireForge()

	RunService.RenderStepped:Connect(function()
		if not (current and current.active and banner.Visible) then
			return
		end
		local left = math.max(0, (current.deadline or 0) - Workspace:GetServerTimeNow())
		local total = if current.turn == current.you then 20 else 3
		bar.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
	end)
end

---------------------------------------------------------------- the Forge

local function rarityColor(mod: string): Color3
	return if mod == "holo" then Color3.fromRGB(150, 200, 255) else Color3.fromRGB(255, 214, 90)
end

-- One tile of the crate strip.
local function tile(mod: string, order: number): Frame
	local info = HotStreak.MODS[mod]
	local frame = Create("Frame", {
		Size = UDim2.fromOffset(96, 120),
		BackgroundColor3 = Color3.fromRGB(28, 24, 38),
		LayoutOrder = order,
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(0, 10) }),
			Create("UIStroke", { Color = rarityColor(mod), Thickness = 2 }),
			Create("TextLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 18),
				Size = UDim2.new(1, 0, 0, 44),
				Text = if mod == "holo" then "◆" else "✦",
				TextScaled = true,
				TextColor3 = rarityColor(mod),
				FontFace = Theme.Font.BodyStrong,
			}),
			Create("TextLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 70),
				Size = UDim2.new(1, 0, 0, 20),
				Text = info.name,
				TextSize = 15,
				TextColor3 = Theme.Color.Text,
				FontFace = Theme.Font.BodyStrong,
			}),
			Create("TextLabel", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(0, 92),
				Size = UDim2.new(1, 0, 0, 16),
				Text = string.upper(info.rarity),
				TextSize = 11,
				TextColor3 = rarityColor(mod),
				FontFace = Theme.Font.BodyStrong,
			}),
		},
	})
	if mod == "holo" then
		frame.BackgroundColor3 = Color3.fromRGB(60, 70, 110)
		Create("UIGradient", { Color = HOLO_COLORS, Rotation = 35, Parent = frame })
	end
	return frame
end

-- The crate: a strip of possible modifiers (drawn from the same odds you rolled with)
-- scrolls past the gold marker, slows down and stops on the one the server rolled.
local function openCrate(mod: string, odds: number, card: number)
	local main = ui.main
	local overlay = Create("Frame", {
		Name = "Forge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(620, 250),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.05,
		ZIndex = 50,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(GOLD, 1.5, 0.2),
			Create("UIScale", { Name = "Pop", Scale = 0.7 }),
		},
		Parent = main,
	})
	Layers.applyScale(overlay)
	Create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 10),
		Size = UDim2.new(1, 0, 0, 24),
		Text = `THE FORGE  ·  {HotStreak.label(card)}{SUITS[(card // 20) + 1]}  ·  Holo {math.floor(
			odds * 100 + 0.5
		)}%  ·  Gold Foil {100 - math.floor(odds * 100 + 0.5)}%`,
		TextColor3 = Theme.Color.GoldSoft,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 15,
		ZIndex = 51,
		Parent = overlay,
	})
	local window = Create("Frame", {
		BackgroundColor3 = Color3.fromRGB(12, 10, 18),
		Position = UDim2.fromOffset(10, 44),
		Size = UDim2.new(1, -20, 0, 140),
		ClipsDescendants = true,
		ZIndex = 51,
		Children = { Create("UICorner", { CornerRadius = UDim.new(0, 12) }) },
		Parent = overlay,
	})
	local strip = Create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, 10),
		Size = UDim2.fromOffset(0, 120),
		AutomaticSize = Enum.AutomaticSize.X,
		ZIndex = 52,
		Children = { Style.list(Enum.FillDirection.Horizontal, 8) },
		Parent = window,
	})
	local COUNT, STOP, STEP = 40, 34, 104
	for i = 1, COUNT do
		local m = if i == STOP then mod elseif math.random() < odds then "holo" else "foil"
		tile(m, i).Parent = strip
	end
	Create("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 0),
		Size = UDim2.new(0, 4, 1, 0),
		BackgroundColor3 = GOLD,
		BorderSizePixel = 0,
		ZIndex = 60,
		Parent = window,
	})
	local result = Create("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 0, 1, -58),
		Size = UDim2.new(1, 0, 0, 48),
		Text = "",
		TextScaled = true,
		FontFace = Font.fromName("Montserrat", Enum.FontWeight.Heavy),
		TextColor3 = rarityColor(mod),
		ZIndex = 51,
		Children = { Create("UIStroke", { Color = Color3.fromRGB(20, 10, 28), Thickness = 3 }) },
		Parent = overlay,
	})
	TweenService
		:Create(
			overlay.Pop,
			TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		:Play()
	-- Land somewhere inside the winning tile, not always dead centre.
	local width = window.AbsoluteSize.X / overlay.Pop.Scale
	local finalX = -((STOP - 1) * STEP + 48) + width / 2 + math.random(-34, 34)
	local spin = TweenService:Create(
		strip,
		TweenInfo.new(4.2, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = UDim2.fromOffset(finalX, 10) }
	)
	local lastTile = 0
	local ticker = RunService.RenderStepped:Connect(function()
		local passed = math.floor((-strip.Position.X.Offset + width / 2) / STEP)
		if passed ~= lastTile then
			lastTile = passed
			local tick = Instance.new("Sound")
			tick.SoundId = "rbxasset://sounds/clickfast.wav"
			tick.Volume = 0.25
			SoundService:PlayLocalSound(tick)
		end
	end)
	spin:Play()
	spin.Completed:Wait()
	ticker:Disconnect()
	for _, child in strip:GetChildren() do
		if child:IsA("Frame") and child.LayoutOrder == STOP then
			local scale = Create("UIScale", { Scale = 1, Parent = child })
			TweenService:Create(
				scale,
				TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1.12 }
			):Play()
		end
	end
	local info = HotStreak.MODS[mod]
	result.Text = `{string.upper(info.name)}!  {info.text}`
	local pop = Create("UIScale", { Scale = 2, Parent = result })
	TweenService
		:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
	if mod == "holo" then
		RoomCamera.kick(0.5, 0.4)
	end
	task.wait(1.8)
	TweenService:Create(overlay.Pop, TweenInfo.new(0.2), { Scale = 0.6 }):Play()
	task.wait(0.2)
	overlay:Destroy()
	-- The card in your hand flashes as it takes the modifier.
	local view = cardViews[card]
	if view then
		local flash = Create("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 12,
			Children = { Create("UICorner", { CornerRadius = UDim.new(0.1, 0) }) },
			Parent = view,
		})
		TweenService:Create(flash, TweenInfo.new(0.5), { BackgroundTransparency = 1 }):Play()
		task.delay(0.5, function()
			flash:Destroy()
		end)
	end
end

local function dragText(n: number): string
	if n < HotStreak.FORGE_MIN then
		return `{n} chip · need {HotStreak.FORGE_MIN}+`
	end
	local holo = math.floor(HotStreak.forgeOdds(n).holo * 100 + 0.5)
	return `{n} chips  ·  <font color="#96C8FF">Holo {holo}%</font>  ·  Foil {100 - holo}%`
end

function HotStreakHud.wireForge()
	local stack = ui.stack
	local box = stack.Instance
	box.Active = true
	ui.dragTag.Text = "Drag chips up, drop on a card"
	box.InputBegan:Connect(function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local mineChips = current and current.you and current.players[current.you].chips or 0
		if forging or mineChips < 1 then
			return
		end
		drag = {
			startY = UserInputService:GetMouseLocation().Y,
			count = 1,
			max = math.min(mineChips, HotStreak.FORGE_MAX),
		}
		stack:lift(1)
		ui.dragTag.Text = dragText(1)
	end)
	UserInputService.InputChanged:Connect(function(input)
		if not drag then
			return
		end
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch
		then
			local dy = drag.startY - UserInputService:GetMouseLocation().Y
			local n = math.clamp(math.floor(dy / 14) + 1, 1, drag.max)
			if n ~= drag.count then
				drag.count = n
				stack:lift(n)
				ui.dragTag.Text = dragText(n)
			end
			layoutHand()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if not drag then
			return
		end
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		local n, card = drag.count, hovered
		drag = nil
		layoutHand()
		ui.dragTag.Text = "Drag chips up, drop on a card"
		if not card or n < HotStreak.FORGE_MIN then
			stack:lift(0)
			if card then
				Toast.show(`Put at least {HotStreak.FORGE_MIN} chips on a card.`, "info", 3)
			end
			return
		end
		forging = true
		local ok, result = pcall(NetClient.invoke, "Streak_Forge", { card = card, chips = n })
		if ok and type(result) == "table" and result.ok then
			task.spawn(function()
				openCrate(result.mod, result.odds or 0, card)
				forging = false
			end)
		else
			forging = false
			stack:lift(0)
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
	end)
	-- The holo sheen drifts across modified cards.
	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		for _, view in cardViews do
			if view.Holo.Visible then
				view.Holo.Sheen.Offset = Vector2.new(math.sin(t * 1.6) * 0.5, 0)
				view.Holo.Sheen.Rotation = 35 + math.sin(t * 0.9) * 20
			end
		end
	end)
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
	ui.stack.Instance.Visible = playing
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
		else `ROUND {state.round} / {state.rounds}`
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
		then "Nothing matches. Draw a card (your streak resets)."
		else `Match: {SUITS[state.suit + 1]} {suitWord} or a {rank}  ·  8s are wild`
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
		if not drag then
			ui.dragTag.Text = if chips < HotStreak.FORGE_MIN
				then "Play without drawing to earn chips"
				else "Drag chips up, drop on a card"
		end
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
