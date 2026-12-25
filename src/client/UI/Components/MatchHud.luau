--!nonstrict
-- The parts of the HUD that the table games share, kept off the middle of the table:
--   * a slim strip at the top: which round it is, what is happening, and the clock
--   * a word that slams in under it at big moments
--   * the players down the left, and Leave game
--   * a row of buttons at the bottom centre while you can pick something
-- A game makes one, fills it in and says when it is on screen.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local FinalCard = require(ReplicatedStorage.Shared.Games.FinalCard)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local LeaveGame = require(script.Parent.LeaveGame)
local PlayerRow = require(script.Parent.PlayerRow)
local Toast = require(script.Parent.Toast)

local MatchHud = {}

local STRIP_TOP = 4 -- while you play the room header hides and the strip takes its place
local STRIP_H = 44
local STRIP_W = 500
MatchHud.BUTTON_H = 64

export type PickButton = {
	text: string,
	width: number,
	fill: Color3,
	rim: Color3,
	key: Enum.KeyCode?,
	press: () -> (),
}

local function newStrip(main: Instance, name: string)
	local round =
		Style.text("Button", "", { LayoutOrder = 1, TextSize = 15, TextColor3 = Theme.Color.GoldSoft })
	local say = Style.text("Button", "", { LayoutOrder = 2, TextSize = 15 })
	Chunky.ink(round)
	Chunky.ink(say)
	local fill = Create("Frame", {
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(0, 1),
	})
	local strip = Create("Frame", {
		Name = `{name}Strip`,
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
					round,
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
	return strip, round, say, fill
end

local function newPop(main: Instance, name: string)
	local pop = Create("TextLabel", {
		Name = `{name}Pop`,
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
	return pop
end

local function newBoard(main: Instance, name: string)
	local board = Create("Frame", {
		Name = `{name}Board`,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(PlayerRow.WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Vertical, PlayerRow.GAP) },
		Parent = main,
	})
	local leaveGame = LeaveGame.new(1000001) -- under the last player
	leaveGame.Instance.Parent = board
	Layers.applyScale(board, nil, function(screen)
		return Vector2.new(math.huge, screen.Y - 48)
	end)
	-- Beside the left rail, which sits nearer the edge on a phone.
	local function place()
		local phone = Viewport.isPhone()
		board.Position = UDim2.new(
			0,
			if phone then 64 - Layers.Edge:get().X else 78,
			0.5,
			if phone then 20 else 0 -- clear of the strip
		)
	end
	Layers.Edge.Changed:Connect(place)
	Viewport.Breakpoint.Changed:Connect(place)
	place()
	return board, leaveGame
end

-- `name` starts the name of every part. `underStrip`: room the game itself needs between the
-- strip and the big word, in pixels.
function MatchHud.new(name: string, underStrip: number)
	local main = Layers.get().Main
	local strip, round, say, fill = newStrip(main, name)
	local pop = newPop(main, name)
	local board, leaveGame = newBoard(main, name)
	local picks = Create("Frame", {
		Name = `{name}Picks`,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Theme.Space.XL),
		Size = UDim2.fromOffset(0, MatchHud.BUTTON_H),
		AutomaticSize = Enum.AutomaticSize.X,
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Horizontal, 14) },
		Parent = main,
	})
	Layers.applyScale(picks)

	local rows: { [number]: any } = {}
	local keys: { { name: string, key: Enum.KeyCode, press: () -> () } } = {}
	local keysOn = false
	local popToken = 0

	local hud = { main = main, round = round, picks = picks }

	function hud.say(text: string, color: Color3?)
		say.Text = text
		say.TextColor3 = color or Theme.Color.Text
	end

	-- How much of the time is left, 0 to 1.
	function hud.clock(left: number)
		fill.Size = UDim2.fromScale(math.clamp(left, 0, 1), 1)
	end

	-- A word that slams in under the strip and fades.
	function hud.pop(text: string, color: Color3)
		popToken += 1
		local token = popToken
		local ink = pop:FindFirstChild("Ink")
		pop.Text = text
		pop.TextColor3 = color
		pop.TextTransparency = 0
		ink.Transparency = 0
		pop.TextSize = 74
		pop.Visible = true
		TweenService:Create(pop, TweenInfo.new(0.22, Enum.EasingStyle.Back), { TextSize = 46 }):Play()
		task.delay(1.1, function()
			if popToken == token then
				TweenService:Create(pop, TweenInfo.new(0.25), { TextTransparency = 1 }):Play()
				TweenService:Create(ink, TweenInfo.new(0.25), { Transparency = 1 }):Play()
			end
		end)
	end

	-- The list's row for player `index` (or any other number), made when first asked for.
	function hud.row(index: number, onTap: ((number) -> ())?)
		if not rows[index] then
			rows[index] = PlayerRow.new(board)
			if onTap then
				rows[index].button.Activated:Connect(function()
					onTap(index)
				end)
			end
		end
		return rows[index]
	end

	-- A button in the row at the bottom, after the ones already there.
	function hud.addPick(props: PickButton)
		local note = Style.text("Meta", "", { LayoutOrder = 2, TextColor3 = Color3.new(1, 1, 1) })
		local label = Style.text("Button", props.text, { LayoutOrder = 1, TextSize = 22 })
		Chunky.ink(label)
		Chunky.ink(note, 2)
		local button = Create("TextButton", {
			Name = "Pick",
			Text = "",
			AutoButtonColor = true,
			LayoutOrder = #picks:GetChildren(),
			Size = UDim2.fromOffset(props.width, MatchHud.BUTTON_H),
			BackgroundColor3 = props.fill,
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
		Chunky.dress(button, props.rim)
		-- Counts when the button goes down, so a pick in the last moment still makes it.
		button.MouseButton1Down:Connect(props.press)
		button.Parent = picks
		if props.key then
			table.insert(keys, { name = `HR_{name}{props.key.Name}`, key = props.key, press = props.press })
		end
		return { button = button, label = label, note = note }
	end

	-- Shows or hides the buttons; their keys work only while they are shown.
	function hud.setPicks(on: boolean)
		picks.Visible = on
		if on == keysOn then
			return
		end
		keysOn = on
		for _, bind in keys do
			if on then
				ContextActionService:BindActionAtPriority(bind.name, function(_, inputState)
					if inputState == Enum.UserInputState.Begin then
						bind.press()
					end
					return Enum.ContextActionResult.Sink
				end, false, 3000, bind.key)
			else
				ContextActionService:UnbindAction(bind.name)
			end
		end
	end

	-- Puts it on screen. In the game the room header hides, so there is more room for the
	-- table; for the audience it stays. Returns where the strip ends, in unscaled pixels.
	function hud.show(playing: boolean, mayLeave: boolean): number
		ScreenState.HideRoomHeader:set(playing)
		local scale = Layers.Scale:get()
		local top = if playing then STRIP_TOP else ScreenState.belowRoomBar()
		hud.stripBottom = (top + STRIP_H) * scale
		strip.Position = UDim2.new(0.5, 0, 0, top * scale)
		pop.Position = UDim2.new(0.5, 0, 0, (top + STRIP_H + underStrip + 8) * scale)
		strip.Visible = true
		board.Visible = true
		leaveGame.Instance.Visible = mayLeave
		Toast.setTop(top + STRIP_H + underStrip + 76)
		local seatRow = main:FindFirstChild("SeatRow")
		if seatRow then
			seatRow.Visible = false -- the players on the left take its place
		end
		return top + STRIP_H
	end

	function hud.hide()
		hud.setPicks(false)
		strip.Visible, board.Visible, pop.Visible = false, false, false
		for _, r in rows do
			r.button:Destroy()
		end
		table.clear(rows)
		local seatRow = main:FindFirstChild("SeatRow")
		if seatRow then
			seatRow.Visible = true
		end
		ScreenState.HideRoomHeader:set(false)
		Toast.setTop(nil)
	end

	hud.stripBottom = 0
	return hud
end

-- "Ruby", "Ruby and Ace", "Ruby, Ace and You"; more than three are just counted.
function MatchHud.names(list: { number }, nameOf: (number) -> string): string
	if #list > 3 then
		return `{#list} players`
	end
	local out = {}
	for _, index in list do
		table.insert(out, nameOf(index))
	end
	local last = table.remove(out)
	return if #out > 0 then `{table.concat(out, ", ")} and {last}` else last or ""
end

-- What a match is played for, to say when it starts.
function MatchHud.prize(state: { prize: number, streak: number }): string
	local prize = `House Prize: {state.prize} chips`
	return if state.streak > 1 then `Game {state.streak} in a row! {prize}` else prize
end

-- What a tiebreak is called, and what to say when it starts. The Final Card comes after the
-- last one.
function MatchHud.tiebreak(state: { tiebreak: number }): string
	return `TIEBREAKER {state.tiebreak} OF {FinalCard.TIEBREAKS}`
end

function MatchHud.sayTied(state: { tied: { number }, tiebreak: number }, nameOf: (number) -> string): string
	return if FinalCard.isDue(state.tiebreak)
		then "Tie again and the Final Card decides!"
		else `{MatchHud.names(state.tied, nameOf)} are tied!`
end

-- Who leads and by how much; nil while nobody has a point. `me`: my own index, if I play.
function MatchHud.lead(players: { { score: number } }, nameOf: (number) -> string, me: number?): string?
	local best, second = nil, nil
	for i, p in players do
		if not best or p.score > players[best].score then
			best, second = i, best
		elseif not second or p.score > players[second].score then
			second = i
		end
	end
	if not (best and second) or players[best].score == 0 then
		return nil
	end
	local gap = players[best].score - players[second].score
	if gap == 0 then
		return "Tied for the lead"
	end
	return `{nameOf(best)} {if best == me then "lead" else "leads"} by {gap}`
end

-- The players' numbers, the highest score first.
function MatchHud.order(players: { { score: number } }): { number }
	local order = {}
	for i in players do
		table.insert(order, i)
	end
	table.sort(order, function(a, b)
		if players[a].score ~= players[b].score then
			return players[a].score > players[b].score
		end
		return a < b
	end)
	return order
end

-- The part of the screen a HUD leaves free, as fractions of its height from the top.
-- `hud` is nil before it has been on screen. `controls`: how high what is at the bottom is.
function MatchHud.clearArea(hud: any?, height: number, controls: number?): (number, number)
	local below = ((controls or MatchHud.BUTTON_H) + Theme.Space.XL + 8) * Layers.Scale:get()
	local inset = GuiService:GetGuiInset().Y -- the strip is placed below Roblox's top bar
	return ((if hud then hud.stripBottom else 0) + inset + 6) / height, 1 - below / height
end

return MatchHud
