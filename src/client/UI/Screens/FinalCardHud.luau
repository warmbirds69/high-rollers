--!nonstrict
-- The Final Card on your screen, kept off the cards:
--   * a slim strip at the top: what is happening, and the clock
--   * the players down the left: who is in it, who has a card, and what was on it
--   * while you can grab a card, each one on the table can be tapped
--   * everyone who isn't in it (the audience, and the other players) taps the name of who they
--     think wins
--
-- The table (FinalCardTable) says when each card has been turned over. Until then nothing here
-- gives a number away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local FinalCard = require(ReplicatedStorage.Shared.Games.FinalCard)
local MatchHud = require(script.Parent.Parent.Components.MatchHud)
local Create = require(script.Parent.Parent.Core.Create)

local FinalCardHud = {}

local TAP_LEAST = 44 -- pixels, for a finger

export type Actions = {
	grab: (number) -> (),
	hover: (number?) -> (), -- the card the mouse is on
	area: (number) -> (Vector2, Vector2), -- where a card is on the screen: middle and size
}

local ui: any = nil
local actions: Actions

local current: any = nil -- the last state
local turned: { [number]: boolean } = {} -- cards that have been turned over
local best: number? = nil -- the highest of them
local guess: number? = nil -- a player, known only here

local function nameOf(index: number): string
	return if index == ui.me then "You" else current.players[index].name
end

local function isIn(index: number?): boolean
	return index ~= nil and table.find(current.final.who, index) ~= nil
end

local function cardOf(index: number): number?
	return table.find(current.final.owners, index)
end

local function canGrab(): boolean
	return current.phase == "grab" and isIn(ui.me) and not cardOf(ui.me)
end

local function canGuess(): boolean
	return (current.phase == "deal" or current.phase == "grab") and not isIn(ui.me) and guess == nil
end

local function onTap(index: number)
	if current and canGuess() and isIn(index) then
		guess = index
		FinalCardHud.refresh()
	end
end

local function build()
	ui = { hud = MatchHud.new("Final", 0), taps = {} }
	for card = 1, FinalCard.TOP do
		local tap = Create("TextButton", {
			Name = `FinalTap{card}`,
			Text = "",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Visible = false,
			Parent = ui.hud.main,
		})
		tap.MouseButton1Down:Connect(function()
			if current and canGrab() and current.final.owners[card] == 0 then
				actions.grab(card)
			end
		end)
		tap.MouseEnter:Connect(function()
			ui.over = card
			actions.hover(card)
		end)
		tap.MouseLeave:Connect(function()
			if ui.over == card then
				ui.over = nil
				actions.hover(nil)
			end
		end)
		ui.taps[card] = tap
	end
end

function FinalCardHud.start(given: Actions)
	actions = given
end

-- The part of the screen the HUD leaves free, as fractions of its height from the top.
function FinalCardHud.clearArea(height: number): (number, number)
	return MatchHud.clearArea(ui and ui.hud, height, 0)
end

---------------------------------------------------------------- parts

local function paintBoard()
	local s = current
	local guessing = canGuess()
	for place, i in MatchHud.order(s.players) do
		local p, r = s.players[i], ui.hud.row(i, onTap)
		local own, inIt, card = i == ui.me, isIn(i), cardOf(i)
		local beaten = card ~= nil and turned[card] and card ~= best
		r.button.LayoutOrder = if inIt then place else place + 100
		r.who.Text = nameOf(i)
		r.score.Text = tostring(p.score)
		local note, color = "", Theme.Color.TextMuted
		if card and turned[card] then
			note = `card {s.final.cards[card]}`
			color = if beaten then Theme.Color.DangerSoft else Theme.Color.GoldSoft
		elseif guess == i then
			note, color = "your call", Theme.Color.GoldSoft
		elseif s.phase == "grab" and inIt then
			note = if card then "ready" else "…"
		end
		r.note.Text = note
		r.note.TextColor3 = color
		r.lamp.BackgroundColor3 = if inIt and not beaten then Theme.Color.Gold else Theme.Color.Line
		r.setPlayer(p.id)
		r.look({
			own = own,
			faded = (not inIt or beaten) and s.phase ~= "over",
			tappable = guessing and inIt,
			mark = if guess == i and not own then Theme.Color.GoldSoft else nil,
		})
	end
end

local function sayGrab(s)
	if canGrab() then
		ui.hud.say("Grab a card! Highest number wins", Theme.Color.GoldSoft)
		return
	elseif canGuess() then
		ui.hud.say("Who gets the highest? Tap a name", Theme.Color.GoldSoft)
		return
	end
	local waiting = {}
	for _, i in s.final.who do
		if not cardOf(i) then
			table.insert(waiting, i)
		end
	end
	ui.hud.say(if #waiting > 0 then `Waiting for {MatchHud.names(waiting, nameOf)}` else "Here we go…")
end

local function sayFlip(s)
	if not best then
		ui.hud.say("Highest number wins…", Theme.Color.GoldSoft)
		return
	end
	local who = s.final.owners[best]
	local value = s.final.cards[best]
	local left = 0
	for _, card in s.final.order do
		left += if turned[card] then 0 else 1
	end
	ui.hud.say(
		if left == 0
			then `{nameOf(who)} {if who == ui.me then "win" else "wins"} it with the {value}!`
			else `{nameOf(who)} {if who == ui.me then "have" else "has"} the {value}. Can anyone beat it?`,
		Theme.Color.GoldSoft
	)
end

---------------------------------------------------------------- state

-- Draws the last state again.
function FinalCardHud.refresh()
	local s = current
	ui.hud.round.Text = "FINAL CARD"
	if s.phase == "deal" then
		ui.hud.say(`Still tied: {MatchHud.names(s.final.who, nameOf)}`, Theme.Color.GoldSoft)
	elseif s.phase == "grab" then
		sayGrab(s)
	elseif s.phase == "flip" then
		sayFlip(s)
	elseif s.winner == ui.me then
		ui.hud.say(`The House Prize is yours: {s.prize} chips`, Theme.Color.GoldSoft)
	else
		local card = cardOf(s.winner) :: number
		ui.hud.say(`{nameOf(s.winner)} wins with the {s.final.cards[card]}`, Theme.Color.GoldSoft)
	end
	for card, tap in ui.taps do
		tap.Visible = canGrab() and s.final.owners[card] == 0
	end
	paintBoard()
end

-- A new match state. `newPhase`: a phase began, not just a card taken or a change of seats.
function FinalCardHud.render(state, me: number?, newPhase: boolean)
	if not state then
		current = nil
		if ui then
			ui.hud.hide()
			for _, tap in ui.taps do
				tap.Visible = false
			end
		end
		turned, best, guess = {}, nil, nil
		return
	end
	if not ui then
		build()
	end
	current = state
	ui.me = me
	if state.phase == "over" then
		for _, card in state.final.order do
			turned[card] = true
		end
		best = cardOf(state.winner)
	end
	local playing = me ~= nil
	ui.hud.show(playing, playing and state.phase ~= "over")
	FinalCardHud.refresh()
	if newPhase and state.phase == "deal" then
		ui.hud.pop("FINAL CARD!", Theme.Color.GoldSoft)
	elseif newPhase and state.phase == "over" then
		ui.hud.pop(
			if state.winner == me then "YOU WIN!" else `{string.upper(nameOf(state.winner))} WINS!`,
			Theme.Color.GoldSoft
		)
	end
end

-- The table has just turned this card over; `last` when it was the last one.
function FinalCardHud.turn(card: number, last: boolean)
	local s = current
	if not (s and s.phase == "flip") then
		return
	end
	turned[card] = true
	if not best or s.final.cards[card] > s.final.cards[best] then
		best = card
	end
	FinalCardHud.refresh()
	if last and guess then
		local right = guess == s.final.owners[best]
		ui.hud.pop(
			if right then "CALLED IT!" else "NOT THIS TIME",
			if right then Theme.Color.GoldSoft else Theme.Color.Text
		)
	end
end

-- Every frame. `t`: seconds since this phase began.
function FinalCardHud.step(t: number)
	if not (ui and current) then
		return
	end
	ui.hud.clock(if current.phase == "grab" then 1 - t / FinalCard.THINK_TIME else 0)
	if canGrab() then
		local corner = ui.hud.main.AbsolutePosition
		for card, tap in ui.taps do
			if tap.Visible then
				local middle, size = actions.area(card)
				tap.Position = UDim2.fromOffset(middle.X - corner.X, middle.Y - corner.Y)
				tap.Size = UDim2.fromOffset(math.max(size.X, TAP_LEAST), math.max(size.Y, TAP_LEAST))
			end
		end
	end
end

return FinalCardHud
