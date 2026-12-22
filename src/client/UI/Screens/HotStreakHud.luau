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
--   chip stack (bottom left): ChipStack component, your match chips

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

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

local HotStreakHud = {}

local GOLD = Theme.Color.Gold
local FIRE = Color3.fromRGB(255, 132, 38)
local SUITS = { "♠", "♥", "♦", "♣" }
local CARD_W = 78
local LIFT = 26

local ui = nil
local current = nil
local selected: { number } = {}
local chosenSuit: number? = nil
local cardViews: { [number]: Frame } = {}
local sending = false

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
	ui.hint.Text = if not mine then "" elseif #selected > 0 and problem then problem else ""
end

local function layoutHand()
	local hand = (current and current.hand) or {}
	local n = #hand
	local spacing = if n <= 1 then 0 else math.min(CARD_W + 6, 640 / (n - 1))
	local width = (n - 1) * spacing + CARD_W
	ui.hand.Size = UDim2.fromOffset(math.max(width, CARD_W), CARD_W * 1.4 + LIFT)
	for i, card in hand do
		local view = cardViews[card]
		if view then
			local order = table.find(selected, card)
			local x = (i - 1) * spacing
			local y = if order then 0 else LIFT
			TweenService:Create(
				view,
				TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Position = UDim2.fromOffset(x, y) }
			):Play()
			view.ZIndex = i
			local badge = view:FindFirstChild("Order")
			badge.Visible = order ~= nil and #selected > 1
			badge.Text = tostring(order or "")
			view.Glow.Enabled = order ~= nil
			local dim = myTurn() and not order and not playable(card)
			view.Dim.Visible = dim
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
	layoutHand()
	refreshControls()
end

local function buildHand()
	local hand = (current and current.hand) or {}
	local keep = {}
	for _, card in hand do
		keep[card] = true
		if not cardViews[card] then
			local view = Create("TextButton", {
				Name = "Card",
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.fromOffset(CARD_W, math.floor(CARD_W * 1.4)),
				Position = UDim2.fromOffset(0, LIFT + 60),
				Parent = ui.hand,
				Children = {
					Create("UIStroke", {
						Name = "Glow",
						Color = GOLD,
						Thickness = 3,
						Enabled = false,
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
				},
			})
			PlayingCard.standard(view, card)
			view.Activated:Connect(function()
				toggle(card)
			end)
			cardViews[card] = view
		end
	end
	for card, view in cardViews do
		if not keep[card] then
			view:Destroy()
			cardViews[card] = nil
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
	local title = Style.text("Meta", "", { LayoutOrder = 1, TextColor3 = Theme.Color.GoldSoft })
	title.Parent = banner
	local line = Style.text("Title", "", { LayoutOrder = 2 })
	line.Parent = banner
	local barBack = Create("Frame", {
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(220, 4),
		LayoutOrder = 3,
		Children = { Style.corner(Theme.Radius.Pill) },
		Parent = banner,
	})
	local bar = Create("Frame", {
		BackgroundColor3 = GOLD,
		Size = UDim2.fromScale(1, 1),
		Children = { Style.corner(Theme.Radius.Pill) },
		Parent = barBack,
	})
	local tagIn = Button.new({ text = "Tag in", variant = "primary", icon = "users", layoutOrder = 4 })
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
		Size = UDim2.fromOffset(0, CARD_W * 1.4 + LIFT),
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
	Layers.applyScale(dock)
	local hand = Create("Frame", {
		Name = "StreakHand",
		BackgroundTransparency = 1,
		LayoutOrder = 1,
		Size = UDim2.fromOffset(CARD_W, CARD_W * 1.4 + LIFT),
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
	local draw = Button.new({ text = "Draw (streak resets)", variant = "secondary", layoutOrder = 3 })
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

	ui = {
		main = main,
		banner = banner,
		title = title,
		line = line,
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
	}

	RunService.RenderStepped:Connect(function()
		if not (current and current.active and banner.Visible) then
			return
		end
		local left = math.max(0, (current.deadline or 0) - Workspace:GetServerTimeNow())
		local total = if current.turn == current.you then 20 else 3
		bar.Size = UDim2.fromScale(math.clamp(left / total, 0, 1), 1)
	end)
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
	local top = state.top and `{HotStreak.label(state.top)}{SUITS[(state.top // 20) + 1]}` or "?"
	ui.title.Text =
		`HOT STREAK · ROUND {state.round}/{state.rounds} · TOP {top} · PLAY {SUITS[state.suit + 1]} OR {HotStreak.label(
			state.top or 2
		)}`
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
		local mine = state.players[state.you]
		ui.stack:setCount(mine.chips)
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
	ui.showName.Text = `{if mine then "You" else data.name}: {comboName(data.cards)}`
	ui.showMath.Text = ""
	ui.showScore.Text = ""
	ui.showExtra.Text = ""
	for _, label in { ui.showName, ui.showMath, ui.showScore, ui.showExtra } do
		label.TextTransparency = 0
		label.UIStroke.Transparency = 0
	end
	pop(show)
	task.spawn(function()
		-- Base counts up, then the multiplier, then the score slams in.
		local steps = 10
		for i = 1, steps do
			if showToken ~= token then
				return
			end
			ui.showMath.Text = `{math.floor(data.base * i / steps)}`
			task.wait(0.03)
		end
		ui.showMath.Text = `{data.base} × {data.mult}`
		task.wait(0.18)
		if showToken ~= token then
			return
		end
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
		local extra = `+{data.chips} chip{if data.chips == 1 then "" else "s"}`
		if data.streak >= 2 then
			extra ..= `   🔥 {data.streak} streak`
		end
		if data.wentOut then
			extra = "WENT OUT! +150   " .. extra
		end
		ui.showExtra.Text = extra
		task.wait(1.1)
		if showToken ~= token then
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
	end)
end

return HotStreakHud
