--!nonstrict
-- Stop the Ball on your screen, kept off the wheel:
--   * a slim strip at the top: the round and its twist, what to do now, and the clock
--   * the players down the left: ball colour, name, how close they are, and Leave game
--   * one gold STOP button at the bottom centre (or Space) while your ball can be stopped
--   * for the player who was just knocked out: the choice of how the next round is played

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local StopTheBall = require(ReplicatedStorage.Shared.Games.StopTheBall)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Button = require(script.Parent.Parent.Components.Button)
local LeaveGame = require(script.Parent.Parent.Components.LeaveGame)
local Toast = require(script.Parent.Parent.Components.Toast)
local BallWheel = require(script.Parent.Parent.Parent.Controllers.BallWheel)

local BallHud = {}

local STRIP_TOP = 4 -- while you play the room header hides and the strip takes its place
local STRIP_BELOW_HEADER = 70
local STRIP_H = 44
local BUTTON_H = 64
local STRIP_W = 470
local ROW_H = 26
local BOARD_W = 190
local PRESS = "HR_StopBall"

local ui: any = nil
local onPress: () -> () = function() end
local onPick: (string) -> () = function() end
local rows: { any } = {}
local popToken = 0
local canPress = false
local stripBottom = 0

local function name(state, index: number, me: number?): string
	return if index == me then "You" else state.players[index].name
end

-- "Ruby", "Ruby and Ace"
local function names(state, list: { number }, me: number?): string
	local out = {}
	for _, index in list do
		table.insert(out, name(state, index, me))
	end
	return table.concat(out, " and ")
end

local function cm(offset: number): string
	local distance = StopTheBall.cm(offset)
	return if distance < 10 then string.format("%.1f cm", distance) else `{math.floor(distance + 0.5)} cm`
end

local function build()
	local main = Layers.get().Main

	local roundLabel =
		Style.text("Button", "", { LayoutOrder = 1, TextSize = 15, TextColor3 = Theme.Color.GoldSoft })
	local say = Style.text("Button", "", { LayoutOrder = 2, TextSize = 15 })
	Chunky.ink(roundLabel)
	Chunky.ink(say)
	local fill = Create("Frame", {
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	})
	local strip = Create("Frame", {
		Name = "BallStrip",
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
					roundLabel,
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

	-- Counts down and calls out big moments, just under the strip.
	local pop = Create("TextLabel", {
		Name = "BallPop",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(360, 60),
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
		Name = "BallBoard",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(BOARD_W, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Vertical, 4) },
		Parent = main,
	})
	local leaveGame = LeaveGame.new(1000000) -- under the last player
	leaveGame.Instance.Parent = board
	Layers.applyScale(board, nil, function(screen)
		return Vector2.new(math.huge, screen.Y - 48)
	end)
	-- Beside the left rail, which sits nearer the edge on a phone.
	local function boardLeft(): number
		return if Viewport.isPhone() then 64 - Layers.Edge:get().X else 78
	end
	local function place()
		board.Position = UDim2.new(0, boardLeft(), 0.5, if Viewport.isPhone() then 20 else 0) -- clear of the strip
	end
	Layers.Edge.Changed:Connect(place)
	Viewport.Breakpoint.Changed:Connect(place)
	place()

	local stop = Button.new({ text = "STOP", variant = "primary", size = "large", width = UDim.new(0, 220) })
	stop.Instance.Name = "StopBall"
	stop.Instance.Size = UDim2.fromOffset(240, BUTTON_H) -- easy to hit on a phone too
	stop.Instance.Visible = false
	-- The button has a UIScale of its own (for presses), so the layer's goes on a holder.
	Layers.applyScale(Create("Frame", {
		Name = "StopHolder",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Theme.Space.XL),
		Size = stop.Instance.Size,
		Children = { stop.Instance },
		Parent = main,
	}))
	-- Counts from the moment the button goes down, not when it is let go.
	stop.Instance.MouseButton1Down:Connect(function()
		onPress()
	end)

	local choices = Create("Frame", {
		Name = "TwistChoice",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Theme.Space.L),
		Size = UDim2.fromOffset(0, 0),
		AutomaticSize = Enum.AutomaticSize.XY,
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Horizontal, 10) },
		Parent = main,
	})
	-- Centred, unless a narrow screen would put it over the players' list.
	local function pastBoard(): number
		return if Viewport.isPhone() then boardLeft() + BOARD_W * Layers.Scale:get() + 8 else 0
	end
	local _, refit = Layers.applyScale(choices, nil, function(screen)
		return Vector2.new(screen.X - pastBoard() - 8, math.huge)
	end)
	local function placeChoices()
		local centre = pastBoard() + choices.AbsoluteSize.X / 2
		local shift = math.max(0, centre - main.AbsoluteSize.X / 2)
		choices.Position = UDim2.new(0.5, shift, 1, -Theme.Space.L)
	end
	choices:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeChoices)
	main:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeChoices)
	Layers.Edge.Changed:Connect(function()
		refit()
		placeChoices()
	end)
	placeChoices()
	for i, id in StopTheBall.LATER_TWISTS do
		local twist = StopTheBall.TWISTS[id]
		local card = Create("TextButton", {
			Name = id,
			Text = "",
			AutoButtonColor = true,
			LayoutOrder = i,
			Size = UDim2.fromOffset(if Viewport.isPhone() then 140 else 158, 76),
			BackgroundColor3 = Theme.Color.Purple,
			Children = {
				Style.corner(Theme.Radius.Card),
				Style.padding(8, 10),
				Create("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					Children = {
						Style.list(
							Enum.FillDirection.Vertical,
							2,
							Enum.HorizontalAlignment.Center,
							Enum.VerticalAlignment.Center
						),
						Style.text("Button", twist.name, { LayoutOrder = 1, Children = { Chunky.ink(nil) } }),
						Style.text("Meta", twist.tip, {
							LayoutOrder = 2,
							AutomaticSize = Enum.AutomaticSize.Y,
							Size = UDim2.fromScale(1, 0),
							TextWrapped = true,
							TextXAlignment = Enum.TextXAlignment.Center,
							TextColor3 = Theme.Color.Text,
						}),
					},
				}),
			},
			Parent = choices,
		})
		Chunky.dress(card, Theme.Color.PurpleSoft)
		card.Activated:Connect(function()
			onPick(id)
		end)
	end

	ui = {
		main = main,
		strip = strip,
		round = roundLabel,
		say = say,
		fill = fill,
		pop = pop,
		board = board,
		leaveGame = leaveGame,
		stop = stop,
		choices = choices,
	}
end

function BallHud.start(press: () -> (), pick: (string) -> ())
	onPress = press
	onPick = pick
end

-- The part of the screen the HUD leaves free, as fractions of its height from the top.
function BallHud.clearArea(height: number): (number, number)
	local below = (BUTTON_H + Theme.Space.XL + 8) * Layers.Scale:get()
	local inset = GuiService:GetGuiInset().Y -- the strip is placed below Roblox's top bar
	return (stripBottom + inset + 6) / height, 1 - below / height
end

-- A word that slams in under the strip and fades.
function BallHud.pop(text: string, color: Color3)
	if not ui then
		return
	end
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
	task.delay(0.65, function()
		if popToken ~= token then
			return
		end
		TweenService:Create(label, TweenInfo.new(0.2), { TextTransparency = 1 }):Play()
		TweenService:Create(ink, TweenInfo.new(0.2), { Transparency = 1 }):Play()
	end)
end

local function setCanPress(on: boolean)
	if canPress == on then
		return
	end
	canPress = on
	ui.stop.Instance.Visible = on
	if on then
		ContextActionService:BindActionAtPriority(PRESS, function(_, inputState)
			if inputState == Enum.UserInputState.Begin then
				onPress()
			end
			return Enum.ContextActionResult.Sink
		end, false, 3000, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)
	else
		ContextActionService:UnbindAction(PRESS)
	end
end

local function row(i: number)
	local have = rows[i]
	if have then
		return have
	end
	local dot = Create("Frame", {
		Size = UDim2.fromOffset(16, 16),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		BackgroundColor3 = BallWheel.COLORS[(i - 1) % #BallWheel.COLORS + 1],
		Children = { Style.corner(Theme.Radius.Pill), Chunky.outline(2) },
	})
	local who = Style.text("Button", "", {
		AutomaticSize = Enum.AutomaticSize.None,
		Position = UDim2.fromOffset(30, 0),
		Size = UDim2.new(1, -92, 1, 0),
		TextSize = 14,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Children = { Chunky.ink(nil) },
	})
	local far = Style.text("Label", "", {
		AutomaticSize = Enum.AutomaticSize.None,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 0),
		Size = UDim2.new(0, 60, 1, 0),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
		Children = { Chunky.ink(nil) },
	})
	-- Only on this player's own row.
	local edge = Create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 2.5, Enabled = false })
	local frame = Create("Frame", {
		Size = UDim2.new(1, 0, 0, ROW_H),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.25,
		Children = { Style.corner(8), dot, who, far, edge },
		Parent = ui.board,
	})
	rows[i] = { frame = frame, dot = dot, who = who, far = far, edge = edge }
	return rows[i]
end

-- Writes a row only when something in it changed (this runs every frame).
local function paint(i: number, order: number, who: string, far: string, faded: boolean, mine: boolean)
	local r = row(i)
	local key = `{order}|{who}|{far}|{faded}|{mine}`
	if r.key == key then
		return
	end
	r.key = key
	r.frame.LayoutOrder = order
	r.frame.BackgroundColor3 = if mine then Theme.Color.PurpleBright else Theme.Color.Panel
	r.frame.BackgroundTransparency = if mine then (if faded then 0.4 else 0) elseif faded then 0.65 else 0.25
	r.edge.Enabled = mine
	r.edge.Transparency = if faded then 0.4 else 0
	r.who.Text = who
	r.who.TextTransparency = if faded then 0.45 else 0
	r.far.Text = far
	r.far.TextColor3 = if far == "Out" then Theme.Color.DangerSoft else Theme.Color.Text
	r.far.TextTransparency = if faded then 0.3 else 0
	r.dot.BackgroundTransparency = if faded then 0.6 else 0
end

local function say(text: string, color: Color3?)
	ui.say.Text = text
	ui.say.TextColor3 = color or Theme.Color.Text
end

-- A new match state from the server.
function BallHud.render(state, round, me: number?)
	if not state then
		if ui then
			setCanPress(false)
			ui.strip.Visible = false
			ui.board.Visible = false
			ui.choices.Visible = false
			ui.pop.Visible = false
			for _, r in rows do
				r.frame:Destroy()
			end
			rows = {}
			local seatRow = ui.main:FindFirstChild("SeatRow")
			if seatRow then
				seatRow.Visible = true
			end
			ScreenState.HideRoomHeader:set(false)
			Toast.setTop(nil)
		end
		return
	end
	if not ui then
		build()
	end
	local scale = Layers.Scale:get()
	-- In the game: no room header, so there is more room for the wheel. Watching: it stays.
	local playing = me ~= nil
	ScreenState.HideRoomHeader:set(playing)
	local top = if playing then STRIP_TOP else STRIP_BELOW_HEADER
	stripBottom = (top + STRIP_H) * scale
	ui.strip.Position = UDim2.new(0.5, 0, 0, top * scale)
	ui.pop.Position = UDim2.new(0.5, 0, 0, (top + STRIP_H + 6) * scale)
	ui.strip.Visible = true
	Toast.setTop(top + STRIP_H + 76)
	local seatRow = ui.main:FindFirstChild("SeatRow")
	if seatRow then
		seatRow.Visible = false -- the players on the left take its place
	end
	ui.board.Visible = state.phase ~= "slam"
	ui.leaveGame.Instance.Visible = playing and state.phase ~= "over"

	if state.phase == "slam" then
		ui.round.Text = "STOP THE BALL"
		say(`House Prize: {state.prize} chips`)
		ui.fill.Size = UDim2.fromScale(0, 1)
	else
		ui.round.Text = string.upper(`Round {state.number} · {StopTheBall.TWISTS[round.params.twist].name}`)
	end

	local choosing = state.phase == "result"
		and state.picker ~= nil
		and state.picker == me
		and not state.picked
	ui.choices.Visible = choosing
	if choosing then
		for _, card in ui.choices:GetChildren() do
			if card:IsA("GuiButton") then
				card.Visible = table.find(state.options, card.Name) ~= nil
			end
		end
	end

	if state.phase == "result" or state.phase == "over" then
		setCanPress(false)
		ui.fill.Size = UDim2.fromScale(0, 1)
		if state.phase == "over" then
			if state.winner == me then
				say("You win the House Prize!", Theme.Color.GoldSoft)
				BallHud.pop("YOU WIN!", Theme.Color.GoldSoft)
			else
				say(`{name(state, state.winner, me)} wins the House Prize!`, Theme.Color.GoldSoft)
			end
		elseif choosing then
			say("You're out. Pick the next round!", Theme.Color.GoldSoft)
		elseif state.picked then
			say(`Next: {StopTheBall.TWISTS[state.nextTwist].name}`, Theme.Color.GoldSoft)
		else
			local out = names(state, state.lost, me)
			local are = if #state.lost > 1 or state.lost[1] == me then "are" else "is"
			say(`{out} {are} out`, Theme.Color.DangerSoft)
			-- Tell this player what happened to their own ball.
			for _, place in state.rank do
				if place.index == me then
					local own, final = StopTheBall.cm(place.own), StopTheBall.cm(place.off)
					if place.hits + place.bumps > 0 and math.abs(own - final) > 2 then
						Toast.show(
							`You stopped it {cm(place.own)} off, then a bump left it {cm(place.off)} off.`,
							"info",
							4
						)
					end
				end
			end
		end
	end
end

-- Every frame while a round is on the wheel. `t`: seconds since braking opened.
function BallHud.step(state, round, me: number?, t: number)
	if not ui or state.phase == "slam" then
		return
	end
	-- Standings: closest first once a ball has stopped, then those still rolling, then out.
	local place = {}
	for _, ball in round.balls do
		local still = ball.braked and ball.speed == 0
		place[ball.index] = {
			text = if still then cm(StopTheBall.offset(round, ball)) elseif ball.braked then "…" else "",
			order = if still
				then math.floor(math.abs(StopTheBall.offset(round, ball)) * 1000)
				else 5000 + ball.index,
		}
	end
	for i, p in state.players do
		local now = place[i]
		if p.out and (p.out < state.number or state.phase ~= "round") then
			paint(i, 20000 - p.out * 100 + i, name(state, i, me), "Out", true, i == me)
		elseif now then
			paint(i, now.order, name(state, i, me), now.text, false, i == me)
		end
	end

	if state.phase ~= "round" then
		return
	end
	local mine = me and StopTheBall.ballOf(round, me)
	setCanPress(
		mine ~= nil and not mine.braked and not round.brakes[me] and t >= 0 and t < StopTheBall.WINDOW
	)
	ui.fill.Size = UDim2.fromScale(math.clamp(1 - t / StopTheBall.WINDOW, 0, 1), 1)
	if t < 0 then
		say(StopTheBall.TWISTS[round.params.twist].tip)
	elseif round.done then
		say("Who's furthest away?")
	elseif not mine then
		say(if me then "You're out. Who's going next?" else "Who's going out next?", Theme.Color.TextMuted)
	elseif not mine.braked then
		say("Tap STOP or press Space", Theme.Color.GoldSoft)
	elseif mine.speed ~= 0 then
		say("Slowing down…")
	else
		say(`You're {cm(StopTheBall.offset(round, mine))} off`)
	end
end

return BallHud
