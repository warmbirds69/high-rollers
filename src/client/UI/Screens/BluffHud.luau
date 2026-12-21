--!nonstrict
-- Called Bluff controls: one slim bar above the seat row while a match runs.
--   left:   the claim to beat (who, how many of which rank) and whose turn / timer
--   middle: your hand as real cards (only you see it); nothing for spectators
--   right:  on your turn, pick a rank and a count, then Raise; or Call Bluff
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
local PlayingCard = require(script.Parent.Parent.Components.PlayingCard)

local BluffHud = {}

BluffHud.BOT_EMOJI = "🤖"

local CENTER_OFFSET = -196 -- same centre line as the seat row (chat column on the right)
local BAR_H = 112
local HAND_CARD = 52

local root: Frame? = nil
local parts: any = {}
local current = nil
local pickRank = 1
local pickCount = 1
local busy = false

-- "5 Kings", "1 Ace"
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

local function column(name: string, width: number, order: number, align: Enum.HorizontalAlignment): Frame
	return Create("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.new(0, width, 1, 0),
		LayoutOrder = order,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 4, align, Enum.VerticalAlignment.Center),
		},
	})
end

local function build()
	---------------------------------------------------------------- left: the claim
	local left = column("Claim", 190, 1, Enum.HorizontalAlignment.Left)
	local who = Style.text("Label", "", { LayoutOrder = 1, TextColor3 = Theme.Color.TextMuted })
	local claimText = Style.text("Heading", "", { LayoutOrder = 2, TextColor3 = Theme.Color.GoldSoft })
	local turn = Style.text("Meta", "", {
		LayoutOrder = 3,
		AutomaticSize = Enum.AutomaticSize.Y,
		Size = UDim2.new(1, 0, 0, 0),
		TextWrapped = true,
	})
	local timerBack: Frame = Create("Frame", {
		Name = "Timer",
		BackgroundColor3 = Theme.Color.Base,
		Size = UDim2.new(1, 0, 0, 4),
		LayoutOrder = 4,
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	local timerFill: Frame = Create("Frame", {
		BackgroundColor3 = Theme.Color.Gold,
		Size = UDim2.fromScale(1, 1),
		Children = { Style.corner(Theme.Radius.Pill) },
		Parent = timerBack,
	})
	who.Parent, claimText.Parent, turn.Parent, timerBack.Parent = left, left, left, left

	---------------------------------------------------------------- middle: your hand
	local hand: Frame = Create("Frame", {
		Name = "Hand",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 5 * (HAND_CARD + 4), 1, 0),
		LayoutOrder = 2,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				4,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
		},
	})

	---------------------------------------------------------------- right: your move
	local right = column("Move", 250, 3, Enum.HorizontalAlignment.Center)
	local rankRow: Frame = Create("Frame", {
		Name = "Ranks",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 34),
		LayoutOrder = 1,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				4,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
		},
		Parent = right,
	})
	local minus: TextButton = Create("TextButton", {
		Text = "–",
		TextSize = 18,
		TextColor3 = Theme.Color.Text,
		FontFace = Theme.Font.BodyStrong,
		AutoButtonColor = true,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(28, 30),
		LayoutOrder = 0,
		Children = { Style.corner(Theme.Radius.Control) },
		Parent = rankRow,
	})
	local count = Style.text("Heading", "1", {
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.fromOffset(30, 30),
		TextXAlignment = Enum.TextXAlignment.Center,
		LayoutOrder = 1,
		Parent = rankRow,
	})
	local plus: TextButton = minus:Clone()
	plus.Text = "+"
	plus.LayoutOrder = 2
	plus.Parent = rankRow
	local rankButtons = {}
	for rank, letter in CalledBluff.RANK_LETTERS do
		local stroke = Style.stroke(Theme.Color.Line, 2, 0)
		local b: TextButton = Create("TextButton", {
			Name = CalledBluff.RANKS[rank],
			Text = letter,
			TextSize = 18,
			FontFace = Font.fromName("Merriweather", Enum.FontWeight.Bold),
			TextColor3 = Color3.fromRGB(22, 20, 26),
			AutoButtonColor = false,
			BackgroundColor3 = Color3.fromRGB(250, 247, 240),
			Size = UDim2.fromOffset(26, 34),
			LayoutOrder = 2 + rank,
			Children = { Style.corner(5), stroke },
			Parent = rankRow,
		})
		b.Activated:Connect(function()
			pickRank = rank
			BluffHud.render(current)
		end)
		rankButtons[rank] = { button = b, stroke = stroke }
	end
	local raise = Button.new({ text = "Raise", variant = "primary", layoutOrder = 1 })
	local call = Button.new({ text = "Call Bluff", variant = "danger", layoutOrder = 2 })
	Create("Frame", {
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 34),
		LayoutOrder = 2,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				8,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
			raise.Instance,
			call.Instance,
		},
		Parent = right,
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
		send({ kind = "raise", count = pickCount, rank = pickRank })
	end)
	call.Activated:Connect(function()
		send({ kind = "call" })
	end)

	local frame: Frame = Create("Frame", {
		Name = "CalledBluff",
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, CENTER_OFFSET, 1, -128),
		Size = UDim2.fromOffset(0, BAR_H),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Panel),
			Style.stroke(Theme.Color.Line),
			Style.padding(8, 14, 8, 14),
			Style.list(
				Enum.FillDirection.Horizontal,
				14,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Center
			),
			left,
			hand,
			right,
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(frame)
	parts = {
		who = who,
		claim = claimText,
		turn = turn,
		timer = timerFill,
		hand = hand,
		move = right,
		count = count,
		rankButtons = rankButtons,
		raise = raise,
		call = call,
	}
	root = frame
	task.spawn(function()
		while true do
			task.wait(0.25)
			if current and current.active then
				BluffHud.render(current)
			end
		end
	end)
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
	local claim = state.claim
	if state.phase == "over" then
		local w = state.winner
		parts.who.Text = "MATCH OVER"
		parts.claim.Text = if w then `{nameOf(state, w)} won!` else "Match over"
		parts.turn.Text = "Thanks for playing."
	elseif claim then
		parts.who.Text = `{string.upper(nameOf(state, claim.by))} CLAIMS AT LEAST`
		parts.claim.Text = BluffHud.claimText(claim)
	else
		parts.who.Text = `ROUND {state.round}`
		parts.claim.Text = "No claim yet"
	end
	local myTurn = state.you ~= nil
		and state.turn == state.you
		and state.phase == "claim"
		and not state.revealing
	local left = math.max(0, (state.deadline or 0) - workspace:GetServerTimeNow())
	if state.phase == "claim" then
		if state.revealing then
			parts.turn.Text = "Cards up!"
		elseif myTurn then
			parts.turn.Text = `Your turn · {math.ceil(left)}s · {state.cardsInPlay} cards in play`
		else
			parts.turn.Text = `{nameOf(state, state.turn)}'s turn · {state.cardsInPlay} cards in play`
		end
	end
	parts.timer.Parent.Visible = myTurn
	parts.timer.Size = UDim2.fromScale(math.clamp(left / 25, 0, 1), 1)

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
			PlayingCard.new(c, HAND_CARD, i).Parent = parts.hand
		end
	end
	parts.hand.Visible = state.hand ~= nil and #state.hand > 0

	parts.move.Visible = myTurn
	-- The board (BluffBoard) shows the table and your cards; this bar is for your move.
	frame.Visible = myTurn or state.phase == "over"
	if myTurn then
		local minimum = CalledBluff.minimumCount(claim, pickRank, state.cardsInPlay)
		if minimum and pickCount < minimum then
			pickCount = minimum
		end
		pickCount = math.min(pickCount, state.cardsInPlay)
		local legal = CalledBluff.isHigher(claim, pickCount, pickRank, state.cardsInPlay)
		parts.count.Text = tostring(pickCount)
		parts.raise:setText(`Raise to {pickCount} {CalledBluff.RANK_LETTERS[pickRank]}`)
		parts.raise:setDisabled(not legal)
		parts.call:setDisabled(claim == nil)
		for rank, b in parts.rankButtons do
			local on = rank == pickRank
			b.stroke.Color = if on then Theme.Color.Gold else Theme.Color.Line
			b.button.Position = UDim2.fromOffset(0, if on then -3 else 0)
		end
	else
		pickCount = 1
	end
end

return BluffHud
