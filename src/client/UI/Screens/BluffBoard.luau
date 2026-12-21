--!nonstrict
-- Called Bluff scoreboard, styled like a TV card-table overlay (ayds's reference):
-- a stack of player rows down the left of the screen, each with a headshot (🤖 for AI
-- players), their cards, name and chip count, and a status tag; under them, the claim
-- to beat. Only your own cards show faces; everyone else's are card backs.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local CalledBluff = require(ReplicatedStorage.Shared.Games.CalledBluff)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local PlayingCard = require(script.Parent.Parent.Components.PlayingCard)

local BluffBoard = {}

local ROW_W = 330
local ROW_H = 50
local MINI = 24 -- mini card width
local DARK = Color3.fromRGB(14, 12, 18)
local RED_TAG = Color3.fromRGB(150, 22, 34)

local root: Frame? = nil
local rows: Frame
local footer: Frame
local footerText: TextLabel
local footerCards: Frame
local drawnKey = ""

local function build()
	rows = Create("Frame", {
		Name = "Rows",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(ROW_W, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 1,
		Children = { Style.list(Enum.FillDirection.Vertical, 2) },
	})
	footerText = Style.text("BodyStrong", "", {
		LayoutOrder = 1,
		TextColor3 = Theme.Color.Text,
	})
	footerCards = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 34),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 2,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				3,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
		},
	})
	footer = Create("Frame", {
		Name = "Claim",
		BackgroundColor3 = DARK,
		BackgroundTransparency = 0.05,
		Size = UDim2.fromOffset(ROW_W, 42),
		LayoutOrder = 2,
		Visible = false, -- the claim banner at the top centre shows this now
		Children = {
			Style.padding(4, 10, 4, 10),
			Style.list(
				Enum.FillDirection.Horizontal,
				10,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			footerText,
			footerCards,
		},
	})
	local frame = Create("Frame", {
		Name = "CalledBluffBoard",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 68, 1, -24),
		Size = UDim2.fromOffset(ROW_W, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 4),
			rows,
			footer,
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(frame)
	root = frame
end

local function headshot(p): GuiObject
	if p.bot then
		return Create("TextLabel", {
			BackgroundColor3 = Theme.Color.Card,
			Size = UDim2.fromOffset(40, 40),
			Text = "🤖",
			TextSize = 24,
			LayoutOrder = 1,
			Children = { Style.corner(6), Style.stroke(Theme.Color.Line) },
		})
	end
	return Create("ImageLabel", {
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(40, 40),
		Image = `rbxthumb://type=AvatarHeadShot&id={p.id}&w=150&h=150`,
		LayoutOrder = 1,
		Children = { Style.corner(6), Style.stroke(Theme.Color.Line) },
	})
end

local function row(state, index: number, p)
	local me = state.you == index
	local out = p.lives <= 0
	local turn = state.turn == index and state.phase == "claim"
	local cards = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(5 * (MINI + 2), ROW_H - 10),
		LayoutOrder = 2,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				2,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
		},
	})
	if me and state.hand then
		for i, c in state.hand do
			PlayingCard.new(c, MINI, i).Parent = cards
		end
	else
		for i = 1, p.cards do
			PlayingCard.new(nil, MINI, i).Parent = cards
		end
	end
	local status = if out
		then "OUT"
		elseif turn then (if me then "YOUR TURN" else "THINKING")
		elseif
			state.claim and state.claim.by == index
		then `CLAIMED {state.claim.count} {CalledBluff.RANK_LETTERS[state.claim.rank]}`
		else ""
	local info = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, -40 - 5 * (MINI + 2) - 20, 1, 0),
		LayoutOrder = 3,
		Children = {
			Style.list(
				Enum.FillDirection.Vertical,
				2,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.text("BodyStrong", string.upper(if me then "You" else p.name), {
				LayoutOrder = 1,
				AutomaticSize = Enum.AutomaticSize.None,
				Size = UDim2.new(1, 0, 0, 16),
				TextTruncate = Enum.TextTruncate.AtEnd,
				TextColor3 = if out then Theme.Color.TextMuted else Theme.Color.Text,
			}),
			Create("TextLabel", {
				LayoutOrder = 2,
				BackgroundColor3 = if turn then Theme.Color.Gold else RED_TAG,
				BackgroundTransparency = if status == "" then 1 else 0,
				Size = UDim2.new(1, 0, 0, 16),
				Text = `{status}{if status ~= "" then "  ·  " else ""}{p.lives} CHIP{if p.lives == 1
					then ""
					else "S"}`,
				TextSize = 11,
				FontFace = Theme.Font.BodyStrong,
				TextColor3 = if turn then Theme.Color.TextOnGold else Theme.Color.Text,
				TextXAlignment = Enum.TextXAlignment.Left,
				Children = { Style.padding(0, 6, 0, 6), Style.corner(3) },
			}),
		},
	})
	return Create("Frame", {
		Name = `Player{index}`,
		BackgroundColor3 = DARK,
		BackgroundTransparency = if out then 0.4 else 0.05,
		Size = UDim2.fromOffset(ROW_W, ROW_H),
		LayoutOrder = index,
		Children = {
			Style.padding(5, 8, 5, 5),
			Style.list(
				Enum.FillDirection.Horizontal,
				8,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			if turn then Create("UIStroke", { Color = Theme.Color.Gold, Thickness = 2 }) else nil,
			headshot(p),
			cards,
			info,
		},
	})
end

function BluffBoard.render(state)
	if not root then
		build()
	end
	local frame = root :: Frame
	if not (state and state.active) then
		frame.Visible = false
		drawnKey = ""
		return
	end
	frame.Visible = true
	-- Redraw only when something on the board changed.
	local parts =
		{ state.turn, state.phase, state.round, if state.hand then table.concat(state.hand, ",") else "" }
	for _, p in state.players do
		table.insert(parts, `{p.lives}/{p.cards}/{if p.bot then 1 else 0}`)
	end
	local claim = state.claim
	table.insert(parts, if claim then `{claim.count}:{claim.rank}:{claim.by}` else "-")
	local key = table.concat(parts, "|")
	if key == drawnKey then
		return
	end
	drawnKey = key
	for _, child in rows:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for i, p in state.players do
		row(state, i, p).Parent = rows
	end
	for _, child in footerCards:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	if state.phase == "over" then
		local w = state.winner and state.players[state.winner]
		footerText.Text = if w
			then `WINNER  {string.upper(if state.you == state.winner then "You" else w.name)}`
			else "MATCH OVER"
	elseif claim then
		footerText.Text = `CLAIM  AT LEAST {claim.count} ×`
		-- Show the claimed rank as a card.
		PlayingCard.new(claim.rank + 10, 24, 1).Parent = footerCards
	else
		footerText.Text = `ROUND {state.round}  ·  {state.cardsInPlay} CARDS IN PLAY`
	end
end

return BluffBoard
