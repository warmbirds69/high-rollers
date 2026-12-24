--!nonstrict
-- Called Bluff players down the left edge, in the same rows as the other table games: name,
-- how many cards they hold and their chips. Whoever's turn it is gets a gold edge.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local PlayerRow = require(script.Parent.Parent.Components.PlayerRow)

local BluffBoard = {}

local TOP = 52 -- on a phone, level with the bottom of the match strip

local root: Frame? = nil
local rows: { any } = {} -- by player index

local function build(): Frame
	local frame = Create("Frame", {
		Name = "CalledBluffBoard",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(PlayerRow.WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = { Style.list(Enum.FillDirection.Vertical, PlayerRow.GAP) },
		Parent = Layers.get().Main,
	})
	Layers.applyScale(frame, nil, function(screen)
		-- A phone keeps the corner below for Sort and Leave game (BluffHud).
		local below = if Viewport.isPhone() then 92 else 0
		return Vector2.new(math.huge, screen.Y - TOP - 8 - below)
	end)
	-- Beside the left rail, which sits nearer the edge on a phone.
	local function place()
		local phone = Viewport.isPhone()
		frame.AnchorPoint = Vector2.new(0, if phone then 0 else 0.5)
		frame.Position = if phone
			then UDim2.fromOffset(64 - Layers.Edge:get().X, TOP)
			else UDim2.new(0, 78, 0.5, 0)
	end
	Viewport.Breakpoint.Changed:Connect(place)
	Layers.Edge.Changed:Connect(place)
	place()
	return frame
end

function BluffBoard.render(state)
	local frame = root or build()
	root = frame
	local active = state and state.active
	frame.Visible = active == true
	local players = if active then state.players else {}
	for i, p in players do
		local row = rows[i] or PlayerRow.new(frame)
		rows[i] = row
		local own = state.you == i
		local out = p.lives <= 0
		local turn = state.turn == i and state.phase == "claim" and not out
		row.setPlayer(p.id)
		row.button.LayoutOrder = i
		row.who.Text = if own then "You" else p.name
		row.note.Text = if out then "" elseif p.cards == 1 then "1 card" else `{p.cards} cards`
		row.note.TextColor3 = if own then Theme.Color.Text else Theme.Color.TextMuted
		row.score.Text = if out then "Out" else tostring(p.lives * (state.chipValue or 1))
		row.score.TextColor3 = if out then Theme.Color.DangerSoft else Theme.Color.GoldSoft
		row.lamp.BackgroundColor3 = if out then Theme.Color.Line else Theme.Color.Gold
		row.look({ own = own, faded = out, mark = if turn then Theme.Color.GoldBright else nil })
	end
	for i = #rows, #players + 1, -1 do
		rows[i].button:Destroy()
		rows[i] = nil
	end
end

return BluffBoard
