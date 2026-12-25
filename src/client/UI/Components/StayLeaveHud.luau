--!nonstrict
-- The screen of a game where everyone picks Stay or Leave (Dealer's Run, Meltdown), on top of
-- MatchHud:
--   * under the strip, one line about the danger
--   * in the player list: who is still in, who has picked, and what they left with
--   * two buttons while you can pick: Stay and Leave (or S and L)
--   * everyone who isn't in the round (the audience, and players who are out) taps the name of
--     who they think leaves next
--
-- The game's table says when something has been revealed. Until then this shows the scores and
-- totals from before it, so the HUD never gives a result or a pick away. The game brings its
-- own words (Spec).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local MatchHud = require(script.Parent.MatchHud)

local StayLeaveHud = {}

local DANGER_H = 24
local BUTTON_W = 190
local NOBODY = 0 -- the guess that nobody leaves

export type Spec = {
	name: string,
	think: number, -- seconds to pick
	title: string, -- on the strip at the end
	round: string, -- what a round is called: "Run"
	rounds: number,
	last: string, -- what is special about the last round
	-- What to say in the phases that only this game has. `hud` is the HUD itself.
	say: { [string]: (hud: any, state: any) -> () },
	-- The big word for those phases when they are revealed: text and colour, or nil.
	pop: { [string]: (hud: any, state: any) -> (string?, Color3?) },
	notes: (state: any, live: number) -> (string, string), -- on Stay and on Leave
	danger: (state: any) -> (string?, boolean?), -- the line under the strip, and if it's high
	leftWith: (hud: any, state: any) -> string?, -- more words after who left
}

function StayLeaveHud.new(spec: Spec)
	local self = { me = nil :: number?, revealed = true }

	local ui: any = nil
	local onPick: (boolean) -> () = function(_leave: boolean) end
	local canPick = false
	local shown: { any } = {} -- the players as they may be shown now
	local picked: { turn: number, leave: boolean }? = nil -- my own pick, known only here
	local guess: { turn: number, index: number }? = nil
	local hits, tries = 0, 0
	local current: any = nil -- the last state

	function self.name(index: number): string
		return if index == self.me then "You" else current.players[index].name
	end

	function self.names(list: { number }): string
		return MatchHud.names(list, self.name)
	end

	function self.say(text: string, color: Color3?)
		ui.hud.say(text, color)
	end

	-- "The 2 still in get nothing", for a round that ended badly.
	function self.sayCaught(mine: string)
		local caught = {}
		for i, p in current.players do
			if p.caught then
				table.insert(caught, i)
			end
		end
		self.say(
			if self.me and current.players[self.me].caught
				then mine
				else `{self.names(caught)} {if #caught == 1 then "gets" else "get"} nothing`,
			Theme.Color.DangerSoft
		)
	end

	-- For the start of a round.
	function self.sayStandings()
		local s = current
		if s.tied then
			self.say(
				`{self.names(s.tied)} are tied. One more {string.lower(spec.round)}!`,
				Theme.Color.GoldSoft
			)
		elseif s.number == 1 then
			self.say(`House Prize: {s.prize} chips`)
		elseif s.last then
			self.say(spec.last, Theme.Color.GoldSoft)
		else
			self.say(
				MatchHud.lead(shown, self.name, self.me)
					or `Most points after {spec.rounds} {string.lower(spec.round)}s wins`
			)
		end
	end

	local function guessed(): number?
		return if guess and guess.turn == current.turn then guess.index else nil
	end

	local function setGuess(index: number)
		if current and current.phase == "pick" and not canPick and not guessed() then
			guess = { turn = current.turn, index = index }
			self.refresh()
		end
	end

	local function pick(leave: boolean)
		if canPick then
			picked = { turn = current.turn, leave = leave }
			onPick(leave)
			self.refresh()
		end
	end

	local function build()
		local hud = MatchHud.new(spec.name, DANGER_H)
		local danger = Style.text("Button", "", {
			Name = `{spec.name}Danger`,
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
					pick(false)
				end,
			}),
			leave = hud.addPick({
				text = "Leave",
				width = BUTTON_W,
				fill = Theme.Color.GoldBright,
				rim = Theme.Color.GoldSoft,
				key = Enum.KeyCode.L,
				press = function()
					pick(true)
				end,
			}),
		}
	end

	function self.start(fn: (boolean) -> ())
		onPick = fn
	end

	-- The part of the screen the HUD leaves free, as fractions of its height from the top.
	function self.clearArea(height: number): (number, number)
		return MatchHud.clearArea(ui and ui.hud, height)
	end

	---------------------------------------------------------------- parts

	-- `guessing`: this player may still tap a name.
	local function paintBoard(guessing: boolean)
		local s = current
		local mine = guessed()
		for place, i in MatchHud.order(shown) do
			local p, r = shown[i], ui.hud.row(i, setGuess)
			local own = i == self.me
			r.button.LayoutOrder = place
			r.who.Text = self.name(i)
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
			r.lamp.BackgroundColor3 = if p.live
				then Theme.Color.Gold
				elseif p.caught then Theme.Color.Danger
				else Theme.Color.Line
			r.setPlayer(s.players[i].id)
			r.look({
				own = own,
				faded = not p.live and s.phase ~= "over",
				tappable = guessing and p.live,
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

	local function sayPick()
		local s, me = current, self.me
		local live, waiting = {}, {}
		for i, p in s.players do
			if p.live then
				table.insert(live, i)
				if not p.locked and i ~= me then
					table.insert(waiting, i)
				end
			end
		end
		local call = guessed()
		if me and s.players[me].live then
			if canPick then
				self.say(
					if #live > 1 then "Stay or leave?" else "You're the last one in!",
					Theme.Color.GoldSoft
				)
			else
				local mine = if picked and picked.turn == s.turn
					then (if picked.leave then "You picked Leave. " else "You picked Stay. ")
					else ""
				self.say(`{mine}{if #waiting > 0 then `Waiting for {self.names(waiting)}` else "Here we go"}`)
			end
		elseif call then
			self.say(`Your call: {if call == NOBODY then "nobody leaves" else `{self.name(call)} leaves`}`)
		else
			self.say("Who leaves next? Tap a name", Theme.Color.GoldSoft)
		end
		ui.stay.note.Text, ui.leave.note.Text = spec.notes(s, #live)
	end

	local function sayShow()
		local s = current
		if not self.revealed then
			self.say("The picks are in…", Theme.Color.GoldSoft)
			return
		end
		local left, each = s.show.left, s.show.each
		local more = spec.leftWith(self, s) or ""
		if #left == 0 then
			self.say("Everyone stays!")
		elseif #left == 1 then
			self.say(
				`{self.name(left[1])} {if left[1] == self.me then "leave" else "leaves"} alone with {each}!{more}`,
				Theme.Color.GoldSoft
			)
		else
			self.say(`{self.names(left)} leave with {each} each.{more}`, Theme.Color.GoldSoft)
		end
	end

	-- The big word when something is revealed.
	local function pop()
		local s, me = current, self.me
		if s.phase == "show" then
			local left = s.show.left
			local call = guessed()
			if call then
				local right = if call == NOBODY then #left == 0 else table.find(left, call) ~= nil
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
				if s.winner == me then "YOU WIN!" else `{string.upper(self.name(s.winner))} WINS!`,
				Theme.Color.GoldSoft
			)
		elseif spec.pop[s.phase] then
			local text, color = spec.pop[s.phase](self, s)
			if text then
				ui.hud.pop(text, color or Theme.Color.GoldSoft)
			end
		end
	end

	-- "RUN 2", for the start of a round.
	function self.roundName(): string
		return if current.tied
			then "TIEBREAKER"
			elseif current.last then `LAST {string.upper(spec.round)}`
			else `{string.upper(spec.round)} {current.number}`
	end

	---------------------------------------------------------------- state

	-- Draws the last state again.
	function self.refresh()
		local s, me = current, self.me
		local liveMe = me ~= nil and s.players[me].live
		canPick = s.phase == "pick"
			and liveMe
			and not s.players[me].locked
			and not (picked ~= nil and picked.turn == s.turn)
		ui.hud.setPicks(canPick)
		local plain = not s.tied and not s.last
		ui.hud.round.Text = if s.phase == "over"
			then spec.title
			else self.roundName() .. (if plain then ` OF {spec.rounds}` else "")
		if s.phase == "pick" then
			sayPick()
		elseif s.phase == "show" then
			sayShow()
		elseif s.phase ~= "over" then
			spec.say[s.phase](self, s)
		elseif s.winner == me then
			self.say(`The House Prize is yours: {s.prize} chips`, Theme.Color.GoldSoft)
		else
			self.say(`{self.name(s.winner)} wins with {shown[s.winner].score} points`, Theme.Color.GoldSoft)
		end
		local text, high = spec.danger(s)
		ui.danger.Visible = text ~= nil
		ui.danger.Text = text or ""
		ui.danger.TextColor3 = if high then Theme.Color.DangerSoft else Theme.Color.GoldSoft
		paintBoard(s.phase == "pick" and not liveMe and not guessed())
	end

	-- A new match state. `isRevealed`: whether what this phase brings may be seen yet; nil when
	-- only who has picked or who sits where has changed.
	function self.render(state, me: number?, isRevealed: boolean?)
		if not state then
			current = nil
			if ui then
				canPick = false
				ui.hud.hide()
				ui.danger.Visible = false
				shown = {}
				picked, guess = nil, nil
				hits, tries = 0, 0
			end
			return
		end
		if not ui then
			build()
		end
		current = state
		self.me = me
		if isRevealed ~= nil then
			self.revealed = isRevealed
		end
		-- Before the reveal everyone still stands as they did.
		if self.revealed or #shown == 0 then
			shown = {}
			for i, p in state.players do
				shown[i] = { score = p.score, live = p.live, got = p.got, caught = p.caught }
			end
		end
		local playing = me ~= nil
		local bottom = ui.hud.show(playing, playing and state.phase ~= "over")
		ui.danger.Position = UDim2.new(0.5, 0, 0, (bottom + 6) * Layers.Scale:get())
		self.refresh()
		if isRevealed then
			pop()
		end
	end

	-- Every frame. `t`: seconds since this phase began.
	function self.step(t: number)
		if ui and current then
			ui.hud.clock(if current.phase == "pick" then 1 - t / spec.think else 0)
		end
	end

	return self
end

return StayLeaveHud
