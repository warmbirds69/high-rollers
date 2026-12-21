--!nonstrict
-- Called Bluff controls, docked above the seat row while a match runs at the table.
--   top:    the current claim, whose turn it is and their timer
--   middle: your hand (only you see it) - nothing for spectators
--   bottom: on your turn, pick a suit and a count, then Raise; or Call Bluff
-- Everything is a request to the server (Bluff_Act); the server checks every move.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local CalledBluff = require(ReplicatedStorage.Shared.Games.CalledBluff)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Button = require(script.Parent.Parent.Components.Button)
local Toast = require(script.Parent.Parent.Components.Toast)

local BluffHud = {}

BluffHud.SUIT_EMOJI = { "⭐", "🌙", "👑", "💎", "🌹" }
BluffHud.WILD_EMOJI = "🃏"
BluffHud.BOT_EMOJI = "🤖"

local CENTER_OFFSET = -196 -- same centre line as the seat row (chat column on the right)
local WIDTH = 520

local root: Frame? = nil
local parts: any = {}
local current = nil
local pickSuit = 1
local pickCount = 1
local busy = false

function BluffHud.cardText(card: number): string
	return if card == CalledBluff.WILD then BluffHud.WILD_EMOJI else BluffHud.SUIT_EMOJI[card]
end

function BluffHud.claimText(claim): string
	return `{claim.count} × {BluffHud.SUIT_EMOJI[claim.suit]} {CalledBluff.SUITS[claim.suit]}`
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

local function send(request)
	if busy then
		return
	end
	busy = true
	local ok, result = pcall(NetClient.invoke, "Bluff_Act", request)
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

local function build()
	local claimLabel = Style.text("Heading", "", { LayoutOrder = 1 })
	local turnLabel = Style.text("Meta", "", { LayoutOrder = 2 })
	local hand: Frame = Create("Frame", {
		Name = "Hand",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 58),
		LayoutOrder = 3,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
		},
	})

	local suitButtons = {}
	local suits: Frame = Create("Frame", {
		Name = "Suits",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 4,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
		},
	})
	for suit, emoji in BluffHud.SUIT_EMOJI do
		local stroke = Style.stroke(Theme.Color.Line, 2, 0)
		local b: TextButton = Create("TextButton", {
			Name = CalledBluff.SUITS[suit],
			Text = emoji,
			TextSize = 22,
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Color.Card,
			Size = UDim2.fromOffset(52, 38),
			LayoutOrder = suit,
			Children = { Style.corner(Theme.Radius.Control), stroke },
			Parent = suits,
		})
		b.Activated:Connect(function()
			pickSuit = suit
			BluffHud.render(current)
		end)
		suitButtons[suit] = { button = b, stroke = stroke }
	end

	local minus =
		Button.new({ text = "–", variant = "secondary", layoutOrder = 1, width = UDim.new(0, 40) })
	local countLabel = Style.text("Heading", "1", {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.fromOffset(110, 36),
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	local plus = Button.new({ text = "+", variant = "secondary", layoutOrder = 3, width = UDim.new(0, 40) })
	local raise = Button.new({ text = "Raise", variant = "primary", layoutOrder = 4 })
	local call = Button.new({ text = "Call Bluff!", variant = "danger", layoutOrder = 5 })
	local controls: Frame = Create("Frame", {
		Name = "Controls",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		LayoutOrder = 5,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				8,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
			minus.Instance,
			countLabel,
			plus.Instance,
			raise.Instance,
			call.Instance,
		},
	})
	minus.Activated:Connect(function()
		pickCount = math.max(1, pickCount - 1)
		BluffHud.render(current)
	end)
	plus.Activated:Connect(function()
		pickCount += 1
		BluffHud.render(current)
	end)
	raise.Activated:Connect(function()
		send({ kind = "raise", count = pickCount, suit = pickSuit })
	end)
	call.Activated:Connect(function()
		send({ kind = "call" })
	end)

	local frame: Frame = Create("Frame", {
		Name = "CalledBluff",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, CENTER_OFFSET, 1, -150),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(Theme.Color.Gold, 1, 0.5),
			Style.padding(10, 14, 12, 14),
			Style.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center),
			claimLabel,
			turnLabel,
			hand,
			suits,
			controls,
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(frame)
	parts = {
		claim = claimLabel,
		turn = turnLabel,
		hand = hand,
		suits = suits,
		suitButtons = suitButtons,
		controls = controls,
		count = countLabel,
		minus = minus,
		plus = plus,
		raise = raise,
		call = call,
	}
	root = frame
	-- Tick the turn timer.
	task.spawn(function()
		while true do
			task.wait(0.5)
			if current and current.active then
				BluffHud.render(current)
			end
		end
	end)
end

local function card(text: string, order: number): Frame
	return Create("Frame", {
		Name = `Card{order}`,
		BackgroundColor3 = Color3.fromRGB(245, 240, 230),
		Size = UDim2.fromOffset(40, 56),
		LayoutOrder = order,
		Children = {
			Style.corner(6),
			Style.stroke(Theme.Color.Gold, 2, 0),
			Create("TextLabel", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Text = text,
				TextSize = 24,
			}),
		},
	})
end

local shownHand = ""

function BluffHud.render(state)
	current = state
	if not root then
		build()
	end
	local frame = root :: Frame
	if not state or not state.active then
		frame.Visible = false
		shownHand = ""
		return
	end
	frame.Visible = true
	local claim = state.claim
	if state.phase == "over" then
		local w = state.winner
		parts.claim.Text = if w then `{nameOf(state, w)} won Called Bluff!` else "Match over"
		parts.turn.Text = "Thanks for playing."
	elseif claim then
		parts.claim.Text = `{nameOf(state, claim.by)}: at least {BluffHud.claimText(claim)}`
	else
		parts.claim.Text = `Round {state.round}: first claim`
	end
	local myTurn = state.you ~= nil
		and state.turn == state.you
		and state.phase == "claim"
		and not state.revealing
	if state.phase == "claim" then
		local left = math.max(0, (state.deadline or 0) - workspace:GetServerTimeNow())
		if state.revealing then
			parts.turn.Text = "Cards up!"
		elseif myTurn then
			parts.turn.Text = `Your turn · {math.ceil(left)}s · {state.cardsInPlay} cards on the table`
		else
			parts.turn.Text =
				`{nameOf(state, state.turn)} is thinking… · {state.cardsInPlay} cards on the table`
		end
	end

	-- Your hand (redrawn only when it changes).
	local key = if state.hand then table.concat(state.hand, ",") else ""
	if key ~= shownHand then
		shownHand = key
		for _, child in parts.hand:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		for i, c in state.hand or {} do
			card(BluffHud.cardText(c), i).Parent = parts.hand
		end
	end
	parts.hand.Visible = state.hand ~= nil and #state.hand > 0

	parts.suits.Visible = myTurn
	parts.controls.Visible = myTurn
	if myTurn then
		local minimum = CalledBluff.minimumCount(claim, pickSuit, state.cardsInPlay)
		if minimum and pickCount < minimum then
			pickCount = minimum
		end
		pickCount = math.min(pickCount, state.cardsInPlay)
		local legal = CalledBluff.isHigher(claim, pickCount, pickSuit, state.cardsInPlay)
		parts.count.Text = `{pickCount} × {BluffHud.SUIT_EMOJI[pickSuit]}`
		parts.raise:setDisabled(not legal)
		parts.call:setDisabled(claim == nil)
		for suit, b in parts.suitButtons do
			b.stroke.Color = if suit == pickSuit then Theme.Color.Gold else Theme.Color.Line
			b.button.BackgroundColor3 = if suit == pickSuit then Theme.Color.PurpleDeep else Theme.Color.Card
		end
	else
		pickCount = 1
	end
end

function BluffHud.isPlaying(): boolean
	return current ~= nil and current.active == true and current.you ~= nil
end

return BluffHud
