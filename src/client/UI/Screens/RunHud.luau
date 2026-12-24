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

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local DealersRun = require(ReplicatedStorage.Shared.Games.DealersRun)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local LeaveGame = require(script.Parent.Parent.Components.LeaveGame)
local Toast = require(script.Parent.Parent.Components.Toast)

local RunHud = {}

local STRIP_TOP = 4 -- while you play the room header hides and the strip takes its place
local STRIP_BELOW_HEADER = 70
local STRIP_H = 44
local STRIP_W = 500
local DANGER_H = 24
local BUTTON_W, BUTTON_H = 190, 64
local ROW_H = 28
local BOARD_W = 206
local NOBODY = 0 -- the guess that nobody leaves
local STAY_KEY, LEAVE_KEY = "HR_RunStay", "HR_RunLeave"

local ui: any = nil
local onPick: (boolean) -> () = function() end
local rows: { [number]: any } = {} -- by player index; NOBODY for the last one
local popToken = 0
local stripBottom = 0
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

-- "Ruby", "Ruby and Ace", "Ruby, Ace and You"; more than three are just counted.
local function names(list: { number }, me: number?): string
	if #list > 3 then
		return `{#list} players`
	end
	local out = {}
	for _, index in list do
		table.insert(out, nameOf(index, me))
	end
	local last = table.remove(out)
	return if #out > 0 then `{table.concat(out, ", ")} and {last}` else last or ""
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

local function pickButton(name: string, text: string, fill: Color3, rim: Color3, leave: boolean)
	local note = Style.text("Meta", "", { LayoutOrder = 2, TextColor3 = Color3.new(1, 1, 1) })
	local label = Style.text("Button", text, { LayoutOrder = 1, TextSize = 22 })
	Chunky.ink(label)
	Chunky.ink(note, 2)
	local button = Create("TextButton", {
		Name = name,
		Text = "",
		AutoButtonColor = true,
		LayoutOrder = if leave then 2 else 1,
		Size = UDim2.fromOffset(BUTTON_W, BUTTON_H),
		BackgroundColor3 = fill,
		Children = {
			Style.corner(Theme.Radius.Card),
			Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 1, -6),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						0,
						Enum.HorizontalAlignment.Center,
						Enum.VerticalAlignment.Center
					),
					label,
					note,
				},
			}),
		},
	})
	Chunky.dress(button, rim)
	-- Counts when the button goes down, so a pick in the last moment still makes it.
	button.MouseButton1Down:Connect(function()
		RunHud.pick(leave)
	end)
	return { button = button, note = note }
end

local function build()
	local main = Layers.get().Main

	local runLabel =
		Style.text("Button", "", { LayoutOrder = 1, TextSize = 15, TextColor3 = Theme.Color.GoldSoft })
	local say = Style.text("Button", "", { LayoutOrder = 2, TextSize = 15 })
	Chunky.ink(runLabel)
	Chunky.ink(say)
	local fill = Create("Frame", {
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
	})
	local strip = Create("Frame", {
		Name = "RunStrip",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(STRIP_W, STRIP_H),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.08,
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(),
			Chunky.rim(),
			Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 1, -4),
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						12,
						Enum.HorizontalAlignment.Center,
						Enum.VerticalAlignment.Center
					),
					runLabel,
					say,
				},
			}),
			Create("Frame", {
				Name = "Clock",
				AnchorPoint = Vector2.new(0.5, 1),
				Position = UDim2.new(0.5, 0, 1, -5),
				Size = UDim2.new(1, -24, 0, 3),
				BackgroundColor3 = Theme.Color.Line,
				BorderSizePixel = 0,
				Children = { fill },
			}),
		},
		Parent = main,
	})
	Layers.applyScale(strip)

	local danger = Style.text("Button", "", {
		Name = "RunDanger",
		AnchorPoint = Vector2.new(0.5, 0),
		TextSize = 14,
		TextColor3 = Theme.Color.GoldSoft,
		Visible = false,
		Parent = main,
	})
	Chunky.ink(danger)
	Layers.applyScale(danger)

	-- Calls out big moments, just under the strip.
	local pop = Create("TextLabel", {
		Name = "RunPop",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(500, 60),
		Text = "",
		TextSize = 46,
		FontFace = Theme.Font.Title,
		Visible = false,
		ZIndex = 60,
		Parent = main,
	})
	Chunky.ink(pop, 4)
	Layers.applyScale(pop)

	local board = Create("Frame", {
		Name = "RunBoard",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(BOARD_W, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Vertical, 4) },
		Parent = main,
	})
	local leaveGame = LeaveGame.new(1000001) -- under the last player
	leaveGame.Instance.Parent = board
	Layers.applyScale(board, nil, function(screen)
		return Vector2.new(math.huge, screen.Y - 48)
	end)
	-- Beside the left rail, which sits nearer the edge on a phone.
	local function placeBoard()
		local phone = Viewport.isPhone()
		board.Position = UDim2.new(
			0,
			if phone then 64 - Layers.Edge:get().X else 78,
			0.5,
			if phone then 20 else 0 -- clear of the strip
		)
	end
	Layers.Edge.Changed:Connect(placeBoard)
	Viewport.Breakpoint.Changed:Connect(placeBoard)
	placeBoard()

	local stay = pickButton("Stay", "Stay", Theme.Color.Purple, Theme.Color.PurpleSoft, false)
	local leave = pickButton("Leave", "Leave", Theme.Color.GoldBright, Theme.Color.GoldSoft, true)
	local picks = Create("Frame", {
		Name = "RunPicks",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Theme.Space.XL),
		Size = UDim2.fromOffset(BUTTON_W * 2 + 14, BUTTON_H),
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Horizontal, 14), stay.button, leave.button },
		Parent = main,
	})
	Layers.applyScale(picks)

	ui = {
		main = main,
		strip = strip,
		run = runLabel,
		say = say,
		fill = fill,
		danger = danger,
		pop = pop,
		board = board,
		leaveGame = leaveGame,
		picks = picks,
		stay = stay,
		leave = leave,
	}
end

function RunHud.start(pick: (boolean) -> ())
	onPick = pick
end

-- The part of the screen the HUD leaves free, as fractions of its height from the top.
function RunHud.clearArea(height: number): (number, number)
	local below = (BUTTON_H + Theme.Space.XL + 8) * Layers.Scale:get()
	local inset = GuiService:GetGuiInset().Y -- the strip is placed below Roblox's top bar
	return (stripBottom + inset + 6) / height, 1 - below / height
end

---------------------------------------------------------------- parts

-- A word that slams in under the strip and fades.
local function pop(text: string, color: Color3)
	popToken += 1
	local token = popToken
	local label = ui.pop
	local ink = label:FindFirstChild("Ink")
	label.Text = text
	label.TextColor3 = color
	label.TextTransparency = 0
	ink.Transparency = 0
	label.TextSize = 74
	label.Visible = true
	TweenService:Create(label, TweenInfo.new(0.22, Enum.EasingStyle.Back), { TextSize = 46 }):Play()
	task.delay(1.1, function()
		if popToken == token then
			TweenService:Create(label, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
			TweenService:Create(ink, TweenInfo.new(0.25), { Transparency = 1 }):Play()
		end
	end)
end

local function say(text: string, color: Color3?)
	ui.say.Text = text
	ui.say.TextColor3 = color or Theme.Color.Text
end

local function setCanPick(on: boolean)
	if canPick == on then
		return
	end
	canPick = on
	ui.picks.Visible = on
	for _, bind in { { STAY_KEY, Enum.KeyCode.S, false }, { LEAVE_KEY, Enum.KeyCode.L, true } } do
		if on then
			ContextActionService:BindActionAtPriority(bind[1], function(_, inputState)
				if inputState == Enum.UserInputState.Begin then
					RunHud.pick(bind[3])
				end
				return Enum.ContextActionResult.Sink
			end, false, 3000, bind[2])
		else
			ContextActionService:UnbindAction(bind[1])
		end
	end
end

function RunHud.pick(leave: boolean)
	if not canPick then
		return
	end
	picked = { turn = current.turn, leave = leave }
	onPick(leave)
	RunHud.refresh()
end

local function row(index: number)
	local have = rows[index]
	if have then
		return have
	end
	local function text(kind: Style.TextKind, props)
		props.AutomaticSize = Enum.AutomaticSize.None
		props.TextTruncate = Enum.TextTruncate.AtEnd
		props.Children = { Chunky.ink(nil) }
		return Style.text(kind, "", props)
	end
	local lamp = Create("Frame", {
		Size = UDim2.new(0, 5, 1, -10),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		BorderSizePixel = 0,
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	local who = text("Button", {
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -130, 1, 0),
		TextSize = 14,
	})
	local note = text("Label", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -54, 0, 0),
		Size = UDim2.new(0, 56, 1, 0),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local score = text("Button", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 0),
		Size = UDim2.new(0, 46, 1, 0),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local edge = Create(
		"UIStroke",
		{ Thickness = 2.5, Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
	)
	local button = Create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundColor3 = Theme.Color.Panel,
		Children = { Style.corner(8), lamp, who, note, score, edge },
		Parent = ui.board,
	})
	button.Activated:Connect(function()
		setGuess(index)
	end)
	rows[index] = { button = button, lamp = lamp, who = who, note = note, score = score, edge = edge }
	return rows[index]
end

-- `guessing`: this player may still tap a name.
local function paintBoard(me: number?, guessing: boolean)
	local s = current
	local order = {}
	for i in s.players do
		table.insert(order, i)
	end
	table.sort(order, function(a, b)
		if shown[a].score ~= shown[b].score then
			return shown[a].score > shown[b].score
		end
		return a < b
	end)
	local mine = if guess and guess.turn == s.turn then guess.index else nil
	for place, i in order do
		local p, r = shown[i], row(i)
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
		r.button.BackgroundColor3 = if own
			then Theme.Color.PurpleBright
			elseif tappable then Theme.Color.Purple
			else Theme.Color.Panel
		r.button.BackgroundTransparency = if own
			then (if faded then 0.35 else 0)
			elseif faded then 0.5
			else 0.15
		r.who.TextTransparency = if faded then 0.35 else 0
		r.edge.Enabled = own or tappable or mine == i
		r.edge.Color = if own
			then Color3.new(1, 1, 1)
			elseif mine == i then Theme.Color.GoldSoft
			else Theme.Color.PurpleSoft
	end
	local nobody = row(NOBODY)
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
	local best, second = nil, nil
	for i, p in shown do
		if not best or p.score > shown[best].score then
			best, second = i, best
		elseif not second or p.score > shown[second].score then
			second = i
		end
	end
	if not (best and second) or shown[best].score == 0 then
		return `Most points after {DealersRun.ROUNDS} runs wins`
	end
	local gap = shown[best].score - shown[second].score
	if gap == 0 then
		return "Tied for the lead"
	end
	return `{nameOf(best, me)} {if best == me then "lead" else "leads"} by {gap}`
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
		pop(
			if s.tied then "TIEBREAKER" elseif s.last then "LAST RUN" else `RUN {s.number}`,
			Theme.Color.GoldSoft
		)
	elseif s.phase == "flip" then
		if s.flip.hit then
			pop(`A SECOND {s.flip.card}!`, Theme.Color.DangerSoft)
		else
			pop(`+{s.flip.worth}`, Theme.Color.GoldSoft)
		end
	elseif s.phase == "show" then
		local left = s.show.left
		if guess and guess.turn == s.turn then
			local right = if guess.index == NOBODY then #left == 0 else table.find(left, guess.index) ~= nil
			tries += 1
			hits += if right then 1 else 0
			pop(
				if right then `CALLED IT! {hits} OF {tries}` else `{hits} OF {tries} CALLED`,
				if right then Theme.Color.GoldSoft else Theme.Color.Text
			)
		elseif me and table.find(left, me) then
			pop(`+{s.show.each}`, Theme.Color.GoldSoft)
		end
	elseif s.phase == "over" then
		pop(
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
	ui.run.Text = if s.phase == "over"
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
	ui.leaveGame.Instance.Visible = playing and s.phase ~= "over"
end

local function hide()
	setCanPick(false)
	for _, part in { ui.strip, ui.board, ui.pop, ui.danger } do
		part.Visible = false
	end
	for _, r in rows do
		r.button:Destroy()
	end
	rows, shown = {}, {}
	picked, guess = nil, nil
	hits, tries = 0, 0
	local seatRow = ui.main:FindFirstChild("SeatRow")
	if seatRow then
		seatRow.Visible = true
	end
	ScreenState.HideRoomHeader:set(false)
	Toast.setTop(nil)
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
	local scale = Layers.Scale:get()
	-- In the game: no room header, so there is more room for the table. Watching: it stays.
	local playing = me ~= nil
	ScreenState.HideRoomHeader:set(playing)
	local top = if playing then STRIP_TOP else STRIP_BELOW_HEADER
	stripBottom = (top + STRIP_H) * scale
	ui.strip.Position = UDim2.new(0.5, 0, 0, top * scale)
	ui.danger.Position = UDim2.new(0.5, 0, 0, (top + STRIP_H + 6) * scale)
	ui.pop.Position = UDim2.new(0.5, 0, 0, (top + STRIP_H + DANGER_H + 8) * scale)
	ui.strip.Visible = true
	ui.board.Visible = true
	Toast.setTop(top + STRIP_H + DANGER_H + 76)
	local seatRow = ui.main:FindFirstChild("SeatRow")
	if seatRow then
		seatRow.Visible = false -- the players on the left take its place
	end
	RunHud.refresh()
	if isRevealed then
		popFor(state, me)
	end
end

-- Every frame. `t`: seconds since this phase began.
function RunHud.step(t: number)
	if ui and current then
		local left = if current.phase == "pick" then 1 - t / DealersRun.THINK_TIME else 0
		ui.fill.Size = UDim2.fromScale(math.clamp(left, 0, 1), 1)
	end
end

return RunHud
