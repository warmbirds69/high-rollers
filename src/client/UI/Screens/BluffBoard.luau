--!nonstrict
-- Called Bluff players, small and clean down the left edge: a round avatar per player
-- (Discord-style: their equipped frame, the voice halo that grows when they talk and
-- the mic-off badge; the robot's face for AI players), a card-count badge on the avatar, and their
-- name and chips beside it. Whoever's turn it is gets a gold ring that spins.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local BotPortrait = require(script.Parent.Parent.Components.BotPortrait)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

local BluffBoard = {}

local SIZE = 44
local ROW_W = 168
local ROW_W_PHONE = 130
local GAP = 6

local TOP = 52 -- on a phone, level with the bottom of the match strip

local root: Frame? = nil
local grid: UIGridLayout
local shown = 0 -- how many players
local rows: { [number]: any } = {} -- by player id
local spin = 0

-- One column; on a phone narrower rows, and two columns for a full table.
function BluffBoard.layOut()
	local frame = root
	if not frame then
		return
	end
	local phone = Viewport.isPhone()
	local width = if phone then ROW_W_PHONE else ROW_W
	local columns = if phone and shown > 5 then 2 else 1
	grid.CellSize = UDim2.fromOffset(width, SIZE + 8)
	grid.FillDirectionMaxCells = columns
	frame.Size = UDim2.fromOffset(columns * (width + GAP), 0)
	frame.AnchorPoint = Vector2.new(0, if phone then 0 else 0.5)
	frame.Position = if phone
		then UDim2.fromOffset(60 - Layers.Edge:get().X, TOP)
		else UDim2.new(0, 70, 0.55, 0)
end

local function build()
	grid = Create("UIGridLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		CellPadding = UDim2.fromOffset(GAP, GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
	local frame = Create("Frame", {
		Name = "CalledBluffBoard",
		BackgroundTransparency = 1,
		AutomaticSize = Enum.AutomaticSize.Y,
		Visible = false,
		Children = { grid },
		Parent = Layers.get().Main,
	})
	Layers.applyScale(frame, nil, function(screen)
		-- A phone keeps the corner below for Sort and Leave game (BluffHud).
		local below = if Viewport.isPhone() then 92 else 0
		return Vector2.new(math.huge, screen.Y - TOP - 8 - below)
	end)
	root = frame
	Viewport.Breakpoint.Changed:Connect(BluffBoard.layOut)
	Layers.Edge.Changed:Connect(BluffBoard.layOut)
	RunService.RenderStepped:Connect(function(dt)
		if not frame.Visible then
			return
		end
		spin = (spin + dt * 240) % 360
		for _, row in rows do
			row.scale.Scale += ((row.pulse or 1) - row.scale.Scale) * math.min(1, dt * 14)
			if row.ring.Visible then
				row.gradient.Rotation = spin
			end
		end
	end)
	local function paint(userId: number)
		local row = rows[userId]
		if row and row.avatar then
			local level = VoiceController.level(userId)
			row.avatar:setVoiceLevel(level)
			-- The whole circle (frame, ring and badge) swells while they talk.
			row.pulse = 1 + math.clamp(level, 0, 1) * 0.22
			row.avatar:setMuted(VoiceController.isMuted(userId) or VoiceController.isLocallyMuted(userId))
		end
	end
	VoiceController.LevelChanged:Connect(paint)
	VoiceController.MuteChanged:Connect(paint)
	BluffBoard.paint = paint
end

local function newRow(p)
	local scale = Create("UIScale", { Scale = 1 })
	local holder = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(SIZE + 8, SIZE + 8),
		Children = { scale },
	})
	-- Spinning gold ring for the player whose turn it is.
	local gradient = Create("UIGradient", {
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Theme.Color.Gold),
			ColorSequenceKeypoint.new(0.5, Theme.Color.GoldSoft),
			ColorSequenceKeypoint.new(1, Theme.Color.Gold),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0.85),
			NumberSequenceKeypoint.new(1, 0),
		}),
	})
	local ring = Create("Frame", {
		Name = "TurnRing",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Visible = false,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Create("UIStroke", { Color = Color3.new(1, 1, 1), Thickness = 3, Children = { gradient } }),
		},
		Parent = holder,
	})
	local avatar = nil
	if p.bot then
		local portrait = BotPortrait.new(SIZE)
		portrait.AnchorPoint = Vector2.new(0.5, 0.5)
		portrait.Position = UDim2.fromScale(0.5, 0.5)
		portrait.Parent = holder
	else
		avatar = Avatar.new({ userId = p.id, size = SIZE, frame = true })
		avatar.Instance.AnchorPoint = Vector2.new(0.5, 0.5)
		avatar.Instance.Position = UDim2.fromScale(0.5, 0.5)
		avatar.Instance.Parent = holder
	end
	-- Card count badge, bottom right of the circle.
	local cards = Create("TextLabel", {
		Name = "Cards",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, 2, 1, 2),
		Size = UDim2.fromOffset(20, 24),
		BackgroundColor3 = Color3.fromRGB(250, 247, 240),
		Text = "5",
		TextSize = 14,
		FontFace = Theme.Font.Button,
		TextColor3 = Color3.fromRGB(22, 20, 26),
		ZIndex = 5,
		Children = { Style.corner(5), Chunky.outline(2) },
		Parent = holder,
	})
	local name = Style.text("Button", "", {
		LayoutOrder = 1,
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.new(1, 0, 0, 16),
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	Chunky.ink(name)
	local chips = Style.text("Label", "", {
		LayoutOrder = 2,
		TextSize = Theme.TextSize.Meta,
		TextColor3 = Theme.Color.GoldSoft,
	})
	Chunky.ink(chips)
	local frame = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(ROW_W, SIZE + 8),
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				8,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			holder,
			Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, -SIZE - 16, 1, 0),
				LayoutOrder = 2,
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						0,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					name,
					chips,
				},
			}),
		},
		Parent = root,
	})
	return {
		scale = scale,
		pulse = 1,
		frame = frame,
		ring = ring,
		gradient = gradient,
		avatar = avatar,
		cards = cards,
		name = name,
		chips = chips,
		bot = p.bot,
	}
end

function BluffBoard.render(state)
	if not root then
		build()
	end
	local frame = root :: Frame
	local active = state and state.active
	frame.Visible = active == true
	if active and shown ~= #state.players then
		shown = #state.players
		BluffBoard.layOut()
	end
	local seen = {}
	if active then
		for i, p in state.players do
			local row = rows[p.id]
			if row and row.bot ~= p.bot then
				row.frame:Destroy()
				row = nil
			end
			if not row then
				row = newRow(p)
				rows[p.id] = row
				if not p.bot and BluffBoard.paint then
					BluffBoard.paint(p.id)
				end
			end
			seen[p.id] = true
			local out = p.lives <= 0
			row.frame.LayoutOrder = i
			row.name.Text = if state.you == i then "You" else p.name
			row.name.TextColor3 = if out then Theme.Color.TextMuted else Theme.Color.Text
			row.chips.Text = if out then "Out" else `{p.lives * (state.chipValue or 1)} chips`
			row.chips.TextColor3 = if out then Theme.Color.TextMuted else Theme.Color.GoldSoft
			row.cards.Text = tostring(p.cards)
			row.cards.Visible = not out
			row.ring.Visible = state.turn == i and state.phase == "claim" and not out
			row.frame.BackgroundTransparency = 1
			for _, d in row.frame:GetDescendants() do
				if d:IsA("ImageLabel") or d:IsA("ViewportFrame") then
					d.ImageTransparency = if out then 0.6 else 0
				end
			end
		end
	end
	for id, row in rows do
		if not seen[id] then
			row.frame:Destroy()
			rows[id] = nil
		end
	end
end

return BluffBoard
