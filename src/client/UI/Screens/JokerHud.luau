--!nonstrict
-- Don't Get the Joker on your screen, kept off the middle of the table:
--   * a slim strip at the top: which round it is, what is happening, and the clock
--   * the players down the left: score and how many cards they hold. Once per round you can
--     tap the name of who you think has the Joker. The audience taps who will end up with it.
--   * at the bottom your own cards. When someone pulls from you, tap one to push it up. When
--     it's your turn they make way for the backs of the other player's: tap one to reach for
--     it, and again to take it.
--
-- The table (JokerTable) says when something has been shown; until then this shows the scores
-- from before it, so the HUD never gives a result away.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local CardDecks = require(ReplicatedStorage.Shared.Config.CardDecks)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Joker = require(ReplicatedStorage.Shared.Games.Joker)
local CardHand = require(script.Parent.Parent.Components.CardHand)
local MatchHud = require(script.Parent.Parent.Components.MatchHud)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Style = require(script.Parent.Parent.Core.Style)

local JokerHud = {}

local HINT_H = 26 -- the line under the strip
local BUTTON_W = 120
local BESIDE = 24 -- between the cards and the button

local ui: any = nil
local onAct: (string, number) -> () = function(_kind: string, _value: number) end

local current: any = nil -- the last state
local scores: { number } = {} -- as they may be shown now
local shown = false -- what this phase brings may be seen
local paidOuts = false -- and who is paid for getting out
local spotted = false -- and who pointed at the right player
local reached: number? = nil -- the card I tapped, ahead of the server's answer
local guess: { round: number, index: number }? = nil -- the audience's, known only here
local hits, tries = 0, 0

local function nameOf(index: number): string
	return if index == ui.me then "You" else current.players[index].name
end

-- What this turn pays player `index` for getting out, if anything.
local function outOf(index: number?): any
	if current.phase == "show" then
		for _, out in current.flip.outs do
			if out.who == index then
				return out
			end
		end
	end
	return nil
end

local function names(list: { number }): string
	return MatchHud.names(list, nameOf)
end

local function plays(): boolean
	return ui.me ~= nil and current.players[ui.me].live and current.mine ~= nil
end

local function myPull(): boolean
	return current.phase == "pull" and plays() and current.to == ui.me
end

local function pulledFrom(): boolean
	return current.phase == "pull" and plays() and current.from == ui.me
end

local function myGuess(): number?
	if plays() then
		return current.mine.call
	end
	return if guess and guess.round == current.number then guess.index else nil
end

local function mayPoint(): boolean
	if current.phase ~= "pull" and current.phase ~= "show" then
		return false
	end
	return if plays() then current.mine.mayCall else current.open and myGuess() == nil
end

local function point(index: number)
	if not current or index == ui.me or current.players[index].cards == 0 or not mayPoint() then
		return
	elseif plays() then
		onAct("point", index)
	else
		guess = { round = current.number, index = index }
		JokerHud.refresh()
	end
end

local function take()
	if current and myPull() and reached then
		onAct("pull", reached)
	end
end

local function tapCard(i: number)
	if pulledFrom() then
		onAct("lift", i)
	elseif myPull() then
		if reached == i then
			take()
		else
			reached = i
			onAct("reach", i)
			JokerHud.refresh()
		end
	end
end

local function build()
	local hud = MatchHud.new("Joker", HINT_H)
	local hint = Style.text("Button", "", {
		Name = "JokerHint",
		AnchorPoint = Vector2.new(0.5, 0),
		TextSize = 14,
		TextColor3 = Theme.Color.GoldSoft,
		Visible = false,
		Parent = hud.main,
	})
	Chunky.ink(hint)
	Layers.applyScale(hint)
	ui = {
		hud = hud,
		hint = hint,
		hand = CardHand.new("JokerHand", hud.main, tapCard),
		button = hud.addPick({
			text = "Take it",
			width = BUTTON_W,
			fill = Theme.Color.GoldBright,
			rim = Theme.Color.GoldSoft,
			key = Enum.KeyCode.E,
			press = function()
				if pulledFrom() then
					onAct("mix", 1)
				else
					take()
				end
			end,
		}),
	}
	ui.button.note.Text = if UserInputService.KeyboardEnabled then "key E" else ""
end

function JokerHud.start(act: (string, number) -> ())
	onAct = act
end

-- The part of the screen the HUD leaves free, as fractions of its height from the top.
function JokerHud.clearArea(height: number): (number, number)
	return MatchHud.clearArea(ui and ui.hud, height, CardHand.HEIGHT)
end

---------------------------------------------------------------- parts

local function paintBoard()
	local s = current
	local can, call = mayPoint(), myGuess()
	for place, i in MatchHud.order(ui.standing) do
		local p, r = s.players[i], ui.hud.row(i, point)
		local own = i == ui.me
		r.button.LayoutOrder = place
		r.who.Text = nameOf(i)
		r.score.Text = tostring(scores[i])
		local note, color = "", Theme.Color.TextMuted
		local got = p.got
		if s.phase == "joker" and shown and got ~= 0 then
			-- What pointing brought waits for its own moment.
			local lost = if i == s.show.stuck then s.show.lost else 0
			local now = if spotted then got else -lost
			if now ~= 0 then
				note = if now > 0 then `+{now}` else tostring(now)
				color = if now > 0 then Theme.Color.GoldSoft else Theme.Color.DangerSoft
			end
		elseif paidOuts and outOf(i) then
			note, color = `+{outOf(i).won}`, Theme.Color.Success
		elseif call == i then
			note, color = "Joker?", Theme.Color.GoldSoft
		elseif p.live and (s.phase == "pull" or s.phase == "show") then
			note = if p.cards == 0 then "safe" elseif p.cards == 1 then "1 card" else `{p.cards} cards`
			color = if p.cards == 0 then Theme.Color.Success else color
		end
		r.note.Text = note
		r.note.TextColor3 = color
		r.lamp.BackgroundColor3 = if s.phase == "pull" and i == s.to
			then Theme.Color.Gold
			elseif s.phase == "pull" and i == s.from then Theme.Color.PurpleSoft
			else Theme.Color.Line
		r.setPlayer(p.id)
		r.look({
			own = own,
			faded = not p.live and s.phase ~= "over",
			tappable = can and not own and p.cards > 0,
			mark = if call == i then Theme.Color.GoldSoft else nil,
		})
	end
end

local function paintHand()
	local s = current
	local button = ui.button
	if myPull() then
		local backs = table.create(s.players[s.from].cards, false)
		ui.hand.show({
			cards = backs,
			up = s.lift,
			mark = reached,
			live = true,
			deck = CardDecks.of(s.players[s.from].id),
		})
		button.label.Text = "Take it"
		button.button.BackgroundColor3 = if reached then Theme.Color.GoldBright else Theme.Color.Line
	elseif plays() and (s.phase ~= "deal" or shown) and s.phase ~= "joker" and s.phase ~= "over" then
		local mine = pulledFrom()
		local got = if s.phase == "show"
				and s.flip.to == ui.me
				and not s.flip.pair
			then table.find(s.mine.hand, s.mine.card)
			else nil
		ui.hand.show({
			cards = s.mine.hand,
			up = if mine then s.lift else nil,
			mark = if mine then s.hover else got,
			markColor = if mine then Theme.Color.DangerSoft else nil,
			live = mine,
			deck = CardDecks.of(s.players[ui.me].id),
		})
		button.label.Text = "Shuffle"
		button.button.BackgroundColor3 = Theme.Color.GoldBright
	else
		ui.hand.hide()
	end
	-- Beside the cards, which stay in the middle.
	local count = if myPull() then s.players[s.from].cards else if plays() then #s.mine.hand else 0
	ui.hud.picks.AnchorPoint = Vector2.new(0, 1)
	ui.hud.picks.Position = UDim2.new(
		0.5,
		(CardHand.width(count) / 2 + BESIDE) * Layers.Scale:get(),
		1,
		-Theme.Space.XL * Layers.Scale:get()
	)
	ui.hud.setPicks(myPull() or (pulledFrom() and count > 1))
end

local function sayDeal(s)
	if shown and plays() then
		if s.mine.had then
			ui.hud.say("You have the Joker! Get someone to take it", Theme.Color.DangerSoft)
		else
			ui.hud.say(`Somebody else has the Joker. First out: +{s.firstOut}`, Theme.Color.GoldSoft)
		end
	elseif s.tied then
		ui.hud.say(MatchHud.sayTied(s, nameOf), Theme.Color.GoldSoft)
	elseif s.last then
		ui.hud.say("Every pair counts double!", Theme.Color.GoldSoft)
	elseif s.number == 1 then
		ui.hud.say(MatchHud.prize(s))
	else
		ui.hud.say(MatchHud.lead(ui.standing, nameOf, ui.me) or `Most points after {s.rounds} rounds wins`)
	end
end

local function sayPull(s)
	local to, from = nameOf(s.to), nameOf(s.from)
	if myPull() then
		ui.hud.say(
			if reached then "Tap it again to take it" else `Pull a card from {from}`,
			Theme.Color.GoldSoft
		)
	elseif pulledFrom() then
		ui.hud.say(`{to} pulls from you. Push a card up!`, Theme.Color.GoldSoft)
	else
		ui.hud.say(`{to} {if s.to == ui.me then "pull" else "pulls"} from {from}`)
	end
end

local PLACES = { "first", "second", "third" }

local function sayShow(s)
	local flip = s.flip
	if paidOuts and #flip.outs > 0 then
		local said = {}
		for _, out in flip.outs do
			local be = if out.who == ui.me then "are" else "is"
			table.insert(said, `{nameOf(out.who)} {be} out {PLACES[out.place]}: +{out.won}`)
		end
		ui.hud.say(table.concat(said, ". "), Theme.Color.Success)
		return
	end
	local to = nameOf(flip.to)
	local mine = plays() and flip.to == ui.me
	local card = if plays() then s.mine.card else nil
	if not shown then
		ui.hud.say(`{to} {if mine then "take" else "takes"} a card from {nameOf(flip.from)}…`)
	elseif flip.pair then
		local rank = Joker.RANK_NAMES[Joker.rankOf(flip.pair[1])]
		ui.hud.say(`{to} {if mine then "pair" else "pairs"} {rank}: +{flip.won}`, Theme.Color.GoldSoft)
	elseif card == Joker.JOKER then
		ui.hud.say(
			if mine then "You pulled the Joker! Pass it on" else `{to} took the Joker from you!`,
			if mine then Theme.Color.DangerSoft else Theme.Color.GoldSoft
		)
	elseif mine then
		ui.hud.say("No pair. It goes in your hand")
	else
		ui.hud.say(`No pair. {to} keeps it`)
	end
end

local function sayJoker(s)
	local show = s.show
	if not shown then
		ui.hud.say("Only one card is left…", Theme.Color.DangerSoft)
	elseif spotted then
		ui.hud.say(`{names(show.right)} spotted it: +{Joker.CALL}`, Theme.Color.GoldSoft)
	else
		local mine = show.stuck == ui.me
		local lost = if show.lost > 0
			then ` and {if mine then "lose" else "loses"} {show.lost}`
			else ". Nothing to lose!"
		ui.hud.say(
			`{nameOf(show.stuck)} {if mine then "have" else "has"} the Joker{lost}`,
			Theme.Color.DangerSoft
		)
	end
end

local function hintText(s): string?
	local call = myGuess()
	if s.phase ~= "pull" and s.phase ~= "show" then
		return nil
	elseif not plays() then
		return if call
			then `Your call: {nameOf(call)} ends up with the Joker`
			elseif s.open then "Who ends up with the Joker? Tap a name"
			else nil
	elseif call then
		return `You think {nameOf(call)} has the Joker`
	elseif s.mine.mayCall then
		return `Who has the Joker? Tap a name for {Joker.CALL}`
	end
	return nil
end

---------------------------------------------------------------- state

-- Draws the last state again.
function JokerHud.refresh()
	local s = current
	ui.standing = {}
	for i, score in scores do
		ui.standing[i] = { score = score }
	end
	ui.hud.round.Text = if s.phase == "over"
		then "DON'T GET THE JOKER"
		elseif s.tied then MatchHud.tiebreak(s)
		elseif s.last then "LAST ROUND"
		else `ROUND {s.number} OF {s.rounds}`
	if s.phase == "deal" then
		sayDeal(s)
	elseif s.phase == "pull" then
		sayPull(s)
	elseif s.phase == "show" then
		sayShow(s)
	elseif s.phase == "joker" then
		sayJoker(s)
	elseif s.winner == ui.me then
		ui.hud.say(`The House Prize is yours: {s.prize} chips`, Theme.Color.GoldSoft)
	else
		ui.hud.say(`{nameOf(s.winner)} wins with {scores[s.winner]} points`, Theme.Color.GoldSoft)
	end
	local hint = hintText(s)
	ui.hint.Visible = hint ~= nil
	ui.hint.Text = hint or ""
	paintBoard()
	paintHand()
end

-- The scores from before what this phase brings.
local function scoresBefore(s): { number }
	local out = {}
	for i, p in s.players do
		local new = 0
		if s.phase == "show" then
			local bonus = outOf(i)
			new = (if s.flip.to == i then s.flip.won else 0) + (if bonus then bonus.won else 0)
		elseif s.phase == "joker" then
			new = p.got
		end
		out[i] = p.score - new
	end
	return out
end

-- A new match state. `newPhase`: a phase began, not just a card pushed up or a change of seats.
function JokerHud.render(state, me: number?, newPhase: boolean)
	if not state then
		current = nil
		if ui then
			ui.hud.hide()
			ui.hand.hide()
			ui.hint.Visible = false
		end
		scores = {}
		reached, guess = nil, nil
		hits, tries = 0, 0
		return
	end
	if not ui then
		build()
	end
	local mixed = current and current.mixes ~= state.mixes
	current = state
	ui.me = me
	if newPhase then
		shown, paidOuts, spotted = false, false, false
		scores = scoresBefore(state)
	end
	if newPhase or mixed then
		reached = nil -- the card I was reaching for is somewhere else now
	end
	local playing = me ~= nil
	local bottom = ui.hud.show(playing, playing and state.phase ~= "over")
	ui.hint.Position = UDim2.new(0.5, 0, 0, (bottom + 6) * Layers.Scale:get())
	JokerHud.refresh()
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

local function popShow(s)
	if not plays() then
		return
	elseif s.flip.pair and s.flip.to == ui.me then
		ui.hud.pop(`+{s.flip.won}`, Theme.Color.GoldSoft)
	elseif s.mine.card == Joker.JOKER then
		if s.flip.to == ui.me then
			ui.hud.pop("THE JOKER!", Theme.Color.DangerSoft)
		else
			ui.hud.pop("IT'S GONE!", Theme.Color.GoldSoft)
		end
	end
end

local function popStuck(s)
	local call = if plays() then nil else myGuess()
	if call then
		local right = call == s.show.stuck
		tries += 1
		hits += if right then 1 else 0
		ui.hud.pop(
			if right then `CALLED IT! {hits} OF {tries}` else `{hits} OF {tries} CALLED`,
			if right then Theme.Color.GoldSoft else Theme.Color.Text
		)
	else
		ui.hud.pop("THE JOKER!", Theme.Color.DangerSoft)
	end
end

-- The table has just shown what this phase brings: the cards, the pair or who is stuck.
function JokerHud.reveal()
	local s = current
	if not s or shown then
		return
	end
	shown = true
	for i, p in s.players do
		scores[i] = p.score
		if s.phase == "joker" and table.find(s.show.right, i) then
			scores[i] -= Joker.CALL
		elseif outOf(i) then
			scores[i] -= outOf(i).won
		end
	end
	JokerHud.refresh()
	if s.phase == "show" then
		popShow(s)
	elseif s.phase == "joker" then
		popStuck(s)
	end
end

-- And now who is paid for getting out.
function JokerHud.revealOuts()
	local s = current
	if not (s and s.phase == "show") then
		return
	end
	JokerHud.reveal()
	paidOuts = true
	for i, p in s.players do
		scores[i] = p.score
	end
	JokerHud.refresh()
	local mine = outOf(ui.me)
	if mine then
		ui.hud.pop(`{string.upper(PLACES[mine.place])} OUT! +{mine.won}`, Theme.Color.Success)
	end
end

-- And now who pointed at the right player.
function JokerHud.revealCalls()
	local s = current
	if not (s and s.phase == "joker") then
		return
	end
	spotted = true
	for i, p in s.players do
		scores[i] = p.score
	end
	JokerHud.refresh()
	if ui.me and table.find(s.show.right, ui.me) then
		ui.hud.pop(`SPOTTED IT! +{Joker.CALL}`, Theme.Color.GoldSoft)
	end
end

-- Every frame. `t`: seconds since this phase began.
function JokerHud.step(t: number)
	if ui and current then
		ui.hud.clock(if current.phase == "pull" then 1 - t / Joker.THINK_TIME else 0)
	end
end

return JokerHud
