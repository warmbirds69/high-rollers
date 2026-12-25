--!nonstrict
-- Dealer's Run on your screen, kept off the cards:
--   * a slim strip at the top: which run it is, what is happening, and the clock
--   * under it, how many of the cards left would end the run
--   * the players down the left: score, who is still in, who has picked, and Leave game
--   * two buttons at the bottom centre while you can pick: Stay and Leave (or S and L)
--   * everyone who isn't in the run (the audience, and players who are out) taps the name of
--     who they think leaves next
--
-- The table (DealersRunTable) says when something has been revealed. Until then this shows
-- the scores and totals from before it, so the HUD never gives a card or a pick away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local DealersRun = require(ReplicatedStorage.Shared.Games.DealersRun)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local MatchHud = require(script.Parent.Parent.Components.MatchHud)

local RunHud = {}

local DANGER_H = 24
local BUTTON_W = 190
local NOBODY = 0 -- the guess that nobody leaves

local ui: any = nil
local onPick: (boolean) -> () = function() end
local canPick = false

local shown: { any } = {} -- the players as they may be shown now
local revealed = true
local picked: { turn: number, leave: boolean }? = nil -- my own pick, known only here
local guess: { turn: number, index: number }? = nil
local hits, tries = 0, 0
local current: any = nil -- the last state

local function nameOf(index: number, me: number?): string
	return if index == me then "You" else current.players[index].name
end

local function names(list: { number }, me: number?): string
	return MatchHud.names(list, function(index)
		return nameOf(index, me)
	end)
end

local function an(card: number): string
	return if card == 8 or card == 11 then `an {card}` else `a {card}`
end

local function setGuess(index: number)
	local s = current
	if s and s.phase == "pick" and not canPick and not (guess and guess.turn == s.turn) then
		guess = { turn = s.turn, index = index }
		RunHud.refresh()
	end
end

---------------------------------------------------------------- build

local function build()
	local hud = MatchHud.new("Run", DANGER_H)
	local danger = Style.text("Button", "", {
		Name = "RunDanger",
		AnchorPoint = Vector2.new(0.5, 0),
		TextSize = 14,
		TextColor3 = Theme.Color.GoldSoft,
		Visible = false,
		Parent = hud.main,
	})
	Chunky.ink(danger)
	Layers.applyScale(danger)
	ui = {
		hud = hud,
		danger = danger,
		stay = hud.addPick({
			text = "Stay",
			width = BUTTON_W,
			fill = Theme.Color.Purple,
			rim = Theme.Color.PurpleSoft,
			key = Enum.KeyCode.S,
			press = function()
				RunHud.pick(false)
			end,
		}),
		leave = hud.addPick({
			text = "Leave",
			width = BUTTON_W,
			fill = Theme.Color.GoldBright,
			rim = Theme.Color.GoldSoft,
			key = Enum.KeyCode.L,
			press = function()
				RunHud.pick(true)
			end,
		}),
	}
end

function RunHud.start(pick: (boolean) -> ())
	onPick = pick
end

-- The part of the screen the HUD leaves free, as fractions of its height from the top.
function RunHud.clearArea(height: number): (number, number)
	return MatchHud.clearArea(ui and ui.hud, height)
end

---------------------------------------------------------------- parts

local function say(text: string, color: Color3?)
	ui.hud.say(text, color)
end

local function setCanPick(on: boolean)
	canPick = on
	ui.hud.setPicks(on)
end

function RunHud.pick(leave: boolean)
	if not canPick then
		return
	end
	picked = { turn = current.turn, leave = leave }
	onPick(leave)
	RunHud.refresh()
end

-- `guessing`: this player may still tap a name.
local function paintBoard(me: number?, guessing: boolean)
	local s = current
	local mine = if guess and guess.turn == s.turn then guess.index else nil
	for place, i in MatchHud.order(shown) do
		local p, r = shown[i], ui.hud.row(i, setGuess)
		local own = i == me
		r.button.LayoutOrder = place
		r.who.Text = nameOf(i, me)
		r.score.Text = tostring(p.score)
		local note, color = "", Theme.Color.TextMuted
		if p.live then
			if s.phase == "pick" then
				note = if s.players[i].locked then "ready" else "…"
			end
		elseif p.caught then
			note, color = "+0", Theme.Color.DangerSoft
		elseif p.got > 0 then
			note, color = `+{p.got}`, Theme.Color.GoldSoft
		end
		if mine == i then
			note, color = "your call", Theme.Color.GoldSoft
		end
		r.note.Text = note
		r.note.TextColor3 = color
		local tappable = guessing and p.live
		local faded = not p.live and s.phase ~= "over"
		r.lamp.BackgroundColor3 = if p.live
			then Theme.Color.Gold
			elseif p.caught then Theme.Color.Danger
			else Theme.Color.Line
		r.setPlayer(s.players[i].id)
		r.look({
			own = own,
			faded = faded,
			tappable = tappable,
			mark = if mine == i and not own then Theme.Color.GoldSoft else nil,
		})
	end
	local nobody = ui.hud.row(NOBODY, setGuess)
	nobody.button.LayoutOrder = 1000000
	nobody.button.Visible = guessing or mine == NOBODY
	nobody.who.Text = "Nobody"
	nobody.note.Text = if mine == NOBODY then "your call" else ""
	nobody.note.TextColor3 = Theme.Color.GoldSoft
	nobody.lamp.Visible = false
	nobody.button.BackgroundColor3 = if guessing then Theme.Color.Purple else Theme.Color.Panel
	nobody.edge.Enabled = true
	nobody.edge.Color = if mine == NOBODY then Theme.Color.GoldSoft else Theme.Color.PurpleSoft
end

---------------------------------------------------------------- what to say

local function standings(me: number?): string
	return MatchHud.lead(shown, function(index)
		return nameOf(index, me)
	end, me) or `Most points after {DealersRun.ROUNDS} runs wins`
end

local function sayShuffle(s, me: number?)
	if s.tied then
		say(`{names(s.tied, me)} are tied. One more run!`, Theme.Color.GoldSoft)
	elseif s.number == 1 then
		say(`House Prize: {s.prize} chips`)
	elseif s.last then
		say("Every card counts double!", Theme.Color.GoldSoft)
	else
		say(standings(me))
	end
end

local function sayFlip(s, me: number?)
	local flip = s.flip
	if not revealed then
		if DealersRun.tension(flip.risk) > 0.25 then
			say("Here it comes…", Theme.Color.GoldSoft)
		else
			say("The dealer turns a card")
		end
		return
	end
	if flip.hit then
		local caught = {}
		for i, p in s.players do
			if p.caught then
				table.insert(caught, i)
			end
		end
		say(
			if me and s.players[me].caught
				then "The run is over and you were still in. No points"
				else `{names(caught, me)} {if #caught == 1 then "gets" else "get"} nothing`,
			Theme.Color.DangerSoft
		)
	else
		say(`{flip.card} × {flip.worth // flip.card} = {flip.worth} points on the pile`)
	end
end

local function sayPick(s, me: number?)
	local live, waiting = {}, {}
	for i, p in s.players do
		if p.live then
			table.insert(live, i)
			if not p.locked and i ~= me then
				table.insert(waiting, i)
			end
		end
	end
	if me and s.players[me].live then
		if canPick then
			say(if #live > 1 then "Stay or leave?" else "You're the last one in!", Theme.Color.GoldSoft)
		else
			local mine = if picked and picked.turn == s.turn
				then (if picked.leave then "You picked Leave. " else "You picked Stay. ")
				else ""
			say(`{mine}{if #waiting > 0 then `Waiting for {names(waiting, me)}` else "Here we go"}`)
		end
	elseif guess and guess.turn == s.turn then
		say(
			`Your call: {if guess.index == NOBODY then "nobody leaves" else `{nameOf(guess.index, me)} leaves`}`
		)
	else
		say("Who leaves next? Tap a name", Theme.Color.GoldSoft)
	end
	local times = DealersRun.POINTS * (#s.out + 1) * (if s.last then 2 else 1)
	ui.stay.note.Text = `Next card pays × {times}`
	ui.leave.note.Text = if #live > 1 then `{s.pile} alone, or split it` else `Take all {s.pile}`
end

local function sayShow(s, me: number?)
	if not revealed then
		say("The picks are in…", Theme.Color.GoldSoft)
		return
	end
	local left, each = s.show.left, s.show.each
	if #left == 0 then
		say("Everyone stays!")
	elseif #left == 1 then
		say(
			`{nameOf(left[1], me)} {if left[1] == me then "leave" else "leaves"} alone with {each}!`,
			Theme.Color.GoldSoft
		)
	else
		say(`{names(left, me)} leave with {each} each`, Theme.Color.GoldSoft)
	end
end

-- The big word when something is revealed.
local function popFor(s, me: number?)
	if s.phase == "shuffle" then
		ui.hud.pop(
			if s.tied then "TIEBREAKER" elseif s.last then "LAST RUN" else `RUN {s.number}`,
			Theme.Color.GoldSoft
		)
	elseif s.phase == "flip" then
		if s.flip.hit then
			ui.hud.pop(`A SECOND {s.flip.card}!`, Theme.Color.DangerSoft)
		else
			ui.hud.pop(`+{s.flip.worth}`, Theme.Color.GoldSoft)
		end
	elseif s.phase == "show" then
		local left = s.show.left
		if guess and guess.turn == s.turn then
			local right = if guess.index == NOBODY then #left == 0 else table.find(left, guess.index) ~= nil
			tries += 1
			hits += if right then 1 else 0
			ui.hud.pop(
				if right then `CALLED IT! {hits} OF {tries}` else `{hits} OF {tries} CALLED`,
				if right then Theme.Color.GoldSoft else Theme.Color.Text
			)
		elseif me and table.find(left, me) then
			ui.hud.pop(`+{s.show.each}`, Theme.Color.GoldSoft)
		end
	elseif s.phase == "over" then
		ui.hud.pop(
			if s.winner == me then "YOU WIN!" else `{string.upper(nameOf(s.winner, me))} WINS!`,
			Theme.Color.GoldSoft
		)
	end
end

---------------------------------------------------------------- state

-- Draws the last state again.
function RunHud.refresh()
	local s, me = current, ui.me
	local playing = me ~= nil
	setCanPick(
		s.phase == "pick"
			and playing
			and s.players[me].live
			and not s.players[me].locked
			and not (picked ~= nil and picked.turn == s.turn)
	)
	ui.hud.round.Text = if s.phase == "over"
		then "DEALER'S RUN"
		elseif s.tied then "TIEBREAKER"
		elseif s.last then "LAST RUN"
		else `RUN {s.number} OF {DealersRun.ROUNDS}`
	if s.phase == "shuffle" then
		sayShuffle(s, me)
	elseif s.phase == "flip" then
		sayFlip(s, me)
	elseif s.phase == "pick" then
		sayPick(s, me)
	elseif s.phase == "show" then
		sayShow(s, me)
	elseif s.phase == "safe" then
		if revealed then
			say(
				`The next card was {an(s.show.next)}{if s.show.repeats then ": a repeat!" else ". It was safe"}`,
				if s.show.repeats then Theme.Color.DangerSoft else Theme.Color.Text
			)
		else
			say("Everyone got out. What was next?", Theme.Color.GoldSoft)
		end
	elseif s.winner == me then
		say(`The House Prize is yours: {s.prize} chips`, Theme.Color.GoldSoft)
	else
		say(`{nameOf(s.winner, me)} wins with {shown[s.winner].score} points`, Theme.Color.GoldSoft)
	end
	local risky = s.phase == "pick"
	ui.danger.Visible = risky
	if risky then
		ui.danger.Text = `{s.bad} of the {s.cards} cards left {if s.bad == 1 then "ends" else "end"} the run`
		ui.danger.TextColor3 = if s.bad / math.max(1, s.cards) > 0.25
			then Theme.Color.DangerSoft
			else Theme.Color.GoldSoft
	end
	local liveMe = playing and s.players[me].live
	paintBoard(me, s.phase == "pick" and not liveMe and not (guess ~= nil and guess.turn == s.turn))
end

local function hide()
	canPick = false
	ui.hud.hide()
	ui.danger.Visible = false
	shown = {}
	picked, guess = nil, nil
	hits, tries = 0, 0
end

-- A new match state. `isRevealed`: whether what this phase brings may be seen yet; nil when
-- only who has picked or who sits where has changed.
function RunHud.render(state, me: number?, isRevealed: boolean?)
	if not state then
		current = nil
		if ui then
			hide()
		end
		return
	end
	if not ui then
		build()
	end
	current = state
	ui.me = me
	if isRevealed ~= nil then
		revealed = isRevealed
	end
	-- Before the reveal everyone still stands as they did.
	if revealed or #shown == 0 then
		shown = {}
		for i, p in state.players do
			shown[i] = { score = p.score, live = p.live, got = p.got, caught = p.caught }
		end
	end
	local playing = me ~= nil
	local bottom = ui.hud.show(playing, playing and state.phase ~= "over")
	ui.danger.Position = UDim2.new(0.5, 0, 0, (bottom + 6) * Layers.Scale:get())
	RunHud.refresh()
	if isRevealed then
		popFor(state, me)
	end
end

-- Every frame. `t`: seconds since this phase began.
function RunHud.step(t: number)
	if ui and current then
		ui.hud.clock(if current.phase == "pick" then 1 - t / DealersRun.THINK_TIME else 0)
	end
end

return RunHud
