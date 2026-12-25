--!nonstrict
-- Hands Off on your screen, kept off the piles:
--   * a slim strip at the top: which round it is, what is happening, and the clock
--   * the players down the left: score, who has picked, what they took, and Leave game
--   * a button for every pile at the bottom centre while you can pick one (or the 1 to 5 keys)
--   * everyone who isn't playing this round (the audience, and players who aren't part of a
--     tiebreak) uses the same buttons to call which pile gets taken, or none
--
-- The table (HandsOffTable) says when each pile is settled. Until then this shows the scores
-- from before it, so the HUD never gives a result away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local HandsOff = require(ReplicatedStorage.Shared.Games.HandsOff)
local MatchHud = require(script.Parent.Parent.Components.MatchHud)

local HandsOffHud = {}

local BUTTON_W = 96 -- six of them fit beside the chat on a phone
local NONE = 0 -- the call that no pile gets taken
local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five }

local ui: any = nil
local onPick: (number) -> () = function(_pile: number) end

local current: any = nil -- the last state
local shown: { any } = {} -- the players as they may be shown now
local settled: { [number]: boolean } = {} -- piles of this round that are settled
local lastSettled: number? = nil
local picked: { round: number, pile: number }? = nil -- my own pick, known only here
local guess: { round: number, pile: number }? = nil
local hits, tries = 0, 0

local function nameOf(index: number): string
	return if index == ui.me then "You" else current.players[index].name
end

local function names(list: { number }): string
	return MatchHud.names(list, nameOf)
end

local function plays(): boolean
	return ui.me ~= nil and current.players[ui.me].live
end

local function mine(choice: { round: number, pile: number }?): number?
	return if choice and choice.round == current.number then choice.pile else nil
end

local function canPick(): boolean
	return current.phase == "pick" and plays() and not current.players[ui.me].locked and mine(picked) == nil
end

local function canGuess(): boolean
	return current.phase == "pick" and not plays() and mine(guess) == nil
end

local function press(pile: number)
	if current and canPick() and pile ~= NONE then
		picked = { round = current.number, pile = pile }
		onPick(pile)
		HandsOffHud.refresh()
	elseif current and canGuess() then
		guess = { round = current.number, pile = pile }
		HandsOffHud.refresh()
	end
end

local function build()
	local hud = MatchHud.new("Grab", 0)
	local buttons = {}
	for pile = 1, HandsOff.MAX_PILES do
		buttons[pile] = hud.addPick({
			text = "",
			width = BUTTON_W,
			fill = Theme.Color.GoldBright,
			rim = Theme.Color.GoldSoft,
			key = KEYS[pile],
			press = function()
				press(pile)
			end,
		})
		buttons[pile].label.TextSize = 26
		buttons[pile].note.Text = if UserInputService.KeyboardEnabled then `key {pile}` else ""
	end
	local none = hud.addPick({
		text = "None",
		width = BUTTON_W,
		fill = Theme.Color.Purple,
		rim = Theme.Color.PurpleSoft,
		press = function()
			press(NONE)
		end,
	})
	ui = { hud = hud, buttons = buttons, none = none }
end

function HandsOffHud.start(pick: (number) -> ())
	onPick = pick
end

-- The part of the screen the HUD leaves free, as fractions of its height from the top.
function HandsOffHud.clearArea(height: number): (number, number)
	return MatchHud.clearArea(ui and ui.hud, height)
end

---------------------------------------------------------------- parts

local function paintBoard()
	local s = current
	for place, i in MatchHud.order(shown) do
		local p, r = shown[i], ui.hud.row(i)
		r.button.LayoutOrder = place
		r.who.Text = nameOf(i)
		r.score.Text = tostring(p.score)
		local note, color = "", Theme.Color.TextMuted
		if s.phase == "pick" and p.live then
			note = if s.players[i].locked then "ready" else "…"
		elseif p.got then
			note = `+{p.got}`
			color = if p.got > 0 then Theme.Color.GoldSoft else Theme.Color.DangerSoft
		end
		r.note.Text = note
		r.note.TextColor3 = color
		r.lamp.BackgroundColor3 = if p.live then Theme.Color.Gold else Theme.Color.Line
		r.setPlayer(s.players[i].id)
		r.look({ own = i == ui.me, faded = not p.live and s.phase ~= "over" })
	end
end

local function sayDeal(s)
	if s.tied then
		ui.hud.say(MatchHud.sayTied(s, nameOf), Theme.Color.GoldSoft)
	elseif s.number == 1 then
		ui.hud.say(`House Prize: {s.prize} chips`)
	elseif s.last then
		ui.hud.say("Every pile counts double!", Theme.Color.GoldSoft)
	else
		ui.hud.say(MatchHud.lead(shown, nameOf, ui.me) or `Most points after {HandsOff.ROUNDS} rounds wins`)
	end
end

local function sayPick(s)
	local waiting = {}
	for i, p in s.players do
		if p.live and not p.locked and i ~= ui.me then
			table.insert(waiting, i)
		end
	end
	local rest = if #waiting > 0 then `Waiting for {names(waiting)}` else "Hands down!"
	if canPick() then
		ui.hud.say("Grab a pile nobody else wants", Theme.Color.GoldSoft)
	elseif plays() then
		local pile = mine(picked)
		ui.hud.say(if pile then `You went for {s.piles[pile]}. {rest}` else rest)
	elseif canGuess() then
		ui.hud.say("Which pile gets taken?", Theme.Color.GoldSoft)
	else
		local pile = mine(guess) :: number
		ui.hud.say(if pile == NONE then "Your call: none of them" else `Your call: the {s.piles[pile]}`)
	end
end

local function sayShow(s)
	local outcome = if lastSettled then s.show.piles[lastSettled] else nil
	if not outcome then
		ui.hud.say("Hands down!", Theme.Color.GoldSoft)
	elseif #outcome.who == 1 then
		local who = outcome.who[1]
		ui.hud.say(
			`{nameOf(who)} {if who == ui.me then "take" else "takes"} the {outcome.value}!`,
			Theme.Color.GoldSoft
		)
	else
		ui.hud.say(
			`{names(outcome.who)} {if #outcome.who == 2 then "both" else "all"} went for {outcome.value}. Nobody gets it`,
			Theme.Color.DangerSoft
		)
	end
end

---------------------------------------------------------------- state

-- Draws the last state again.
function HandsOffHud.refresh()
	local s = current
	ui.hud.round.Text = if s.phase == "over"
		then "HANDS OFF"
		elseif s.tied then MatchHud.tiebreak(s)
		elseif s.last then "LAST ROUND"
		else `ROUND {s.number} OF {HandsOff.ROUNDS}`
	if s.phase == "deal" then
		sayDeal(s)
	elseif s.phase == "pick" then
		sayPick(s)
	elseif s.phase == "show" then
		sayShow(s)
	elseif s.winner == ui.me then
		ui.hud.say(`The House Prize is yours: {s.prize} chips`, Theme.Color.GoldSoft)
	else
		ui.hud.say(`{nameOf(s.winner)} wins with {shown[s.winner].score} points`, Theme.Color.GoldSoft)
	end
	for pile, button in ui.buttons do
		button.button.Visible = s.piles[pile] ~= nil
		button.label.Text = tostring(s.piles[pile] or "")
	end
	ui.none.button.Visible = canGuess()
	ui.hud.setPicks(canPick() or canGuess())
	paintBoard()
end

-- A new match state. `newPhase`: a phase began, not just a pick or a change of seats.
function HandsOffHud.render(state, me: number?, newPhase: boolean)
	if not state then
		current = nil
		if ui then
			ui.hud.hide()
		end
		shown, settled = {}, {}
		picked, guess, lastSettled = nil, nil, nil
		hits, tries = 0, 0
		return
	end
	if not ui then
		build()
	end
	current = state
	ui.me = me
	if newPhase then
		lastSettled = nil
		settled = {}
		shown = {}
		for i, p in state.players do
			-- The reveal has yet to show who took what.
			local hidden = state.phase == "show"
			shown[i] = {
				score = p.score - (if hidden then p.got else 0),
				live = p.live,
				got = nil,
			}
		end
	end
	local playing = me ~= nil
	ui.hud.show(playing, playing and state.phase ~= "over")
	HandsOffHud.refresh()
	if newPhase and state.phase == "deal" then
		ui.hud.pop(
			if state.tied
				then MatchHud.tiebreak(state)
				elseif state.last then "LAST ROUND"
				else `ROUND {state.number}`,
			Theme.Color.GoldSoft
		)
	elseif newPhase and state.phase == "over" then
		ui.hud.pop(
			if state.winner == me then "YOU WIN!" else `{string.upper(nameOf(state.winner))} WINS!`,
			Theme.Color.GoldSoft
		)
	end
end

-- The table has just settled this pile.
function HandsOffHud.settle(pile: number)
	local s = current
	if not (s and s.phase == "show") or settled[pile] then
		return
	end
	settled[pile] = true
	lastSettled = pile
	local outcome = s.show.piles[pile]
	local alone = #outcome.who == 1
	for _, i in outcome.who do
		shown[i].got = if alone then outcome.value else 0
		shown[i].score = s.players[i].score
	end
	if table.find(outcome.who, ui.me) then
		ui.hud.pop(
			if alone then `+{outcome.value}` else "HANDS OFF!",
			if alone then Theme.Color.GoldSoft else Theme.Color.DangerSoft
		)
	end
	HandsOffHud.refresh()
end

-- Every pile is settled: whether the audience called it.
function HandsOffHud.settledAll()
	local s = current
	if not (s and s.phase == "show") then
		return
	end
	local call = mine(guess)
	if not call then
		return
	end
	local taken = {}
	for pile, outcome in s.show.piles do
		if #outcome.who == 1 then
			table.insert(taken, pile)
		end
	end
	local right = if call == NONE then #taken == 0 else table.find(taken, call) ~= nil
	tries += 1
	hits += if right then 1 else 0
	ui.hud.pop(
		if right then `CALLED IT! {hits} OF {tries}` else `{hits} OF {tries} CALLED`,
		if right then Theme.Color.GoldSoft else Theme.Color.Text
	)
end

-- Every frame. `t`: seconds since this phase began.
function HandsOffHud.step(t: number)
	if ui and current then
		ui.hud.clock(if current.phase == "pick" then 1 - t / HandsOff.THINK_TIME else 0)
	end
end

return HandsOffHud
