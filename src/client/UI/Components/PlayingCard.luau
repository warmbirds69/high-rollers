--!nonstrict
-- A real-looking playing card drawn in UI (the hand, and the 3D cards' SurfaceGuis).
-- Called Bluff cards: rank + 10 * suit (suits ♠ ♥ ♦ ♣), 0 = Joker (wild).
--   face: white card, corner index (rank over suit) top-left and bottom-right,
--         a big suit pip in the middle; hearts and diamonds red, spades and clubs black
--   Joker: purple and gold, "JOKER" and a star
--   back: deep purple with a gold frame and the HIGH ROLLERS crown

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local CalledBluff = require(ReplicatedStorage.Shared.Games.CalledBluff)
local Create = require(script.Parent.Parent.Core.Create)

local PlayingCard = {}

local SUITS = { "♠", "♥", "♦", "♣" }
local RED = Color3.fromRGB(196, 30, 46)
local BLACK = Color3.fromRGB(22, 20, 26)
local PAPER = Color3.fromRGB(250, 247, 240)
local SERIF = Font.fromName("Merriweather", Enum.FontWeight.Bold)

local function label(props)
	return Create("TextLabel", {
		BackgroundTransparency = 1,
		TextScaled = true,
		FontFace = SERIF,
		Children = props.Children,
		Name = props.Name,
		Text = props.Text,
		TextColor3 = props.TextColor3,
		AnchorPoint = props.AnchorPoint,
		Position = props.Position,
		Size = props.Size,
		Rotation = props.Rotation or 0,
		ZIndex = props.ZIndex or 2,
	})
end

-- Fills `holder` (any size, card aspect 5:7 looks best) with the card's face.
function PlayingCard.face(holder: GuiObject, card: number)
	local rank = CalledBluff.rankOf(card)
	holder.BackgroundColor3 = PAPER
	holder.BackgroundTransparency = 0
	Create("UICorner", { CornerRadius = UDim.new(0.1, 0), Parent = holder })
	Create("UIStroke", { Color = Color3.fromRGB(200, 192, 176), Thickness = 1, Parent = holder })
	if rank == CalledBluff.WILD then
		holder.BackgroundColor3 = Theme.Color.PurpleDeep
		label({
			Text = "★",
			TextColor3 = Theme.Color.Gold,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.42),
			Size = UDim2.fromScale(0.7, 0.45),
		}).Parent =
			holder
		label({
			Text = "JOKER",
			TextColor3 = Theme.Color.GoldSoft,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.8),
			Size = UDim2.fromScale(0.82, 0.16),
		}).Parent =
			holder
		Create("UIStroke", { Color = Theme.Color.Gold, Thickness = 2, Parent = holder })
		return
	end
	PlayingCard.drawFace(holder, CalledBluff.RANK_LETTERS[rank], CalledBluff.suitOf(card))
end

-- A plain face: `letter` (A, K, 10, 7...) and suit 0-3 (♠ ♥ ♦ ♣) on white card.
function PlayingCard.drawFace(holder: GuiObject, letter: string, suitIndex: number)
	holder.BackgroundColor3 = PAPER
	holder.BackgroundTransparency = 0
	if not holder:FindFirstChildOfClass("UICorner") then
		Create("UICorner", { CornerRadius = UDim.new(0.1, 0), Parent = holder })
		Create("UIStroke", { Color = Color3.fromRGB(200, 192, 176), Thickness = 1, Parent = holder })
	end
	local suit = suitIndex + 1
	local color = if suit == 2 or suit == 3 then RED else BLACK
	local function index(corner: boolean)
		local frame = Create("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = if corner then Vector2.new(1, 1) else Vector2.zero,
			Position = if corner then UDim2.fromScale(0.95, 0.96) else UDim2.fromScale(0.05, 0.04),
			Size = UDim2.fromScale(0.3, 0.36),
			Rotation = if corner then 180 else 0,
			Parent = holder,
		})
		label({ Text = letter, TextColor3 = color, Size = UDim2.fromScale(1, 0.58) }).Parent = frame
		label({
			Text = SUITS[suit],
			TextColor3 = color,
			Position = UDim2.fromScale(0, 0.56),
			Size = UDim2.fromScale(1, 0.44),
		}).Parent =
			frame
	end
	index(false)
	index(true)
	label({
		Text = SUITS[suit],
		TextColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.44),
		Size = UDim2.fromScale(0.56, 0.42),
	}).Parent =
		holder
	-- The rank letter, large under the pip, like a court card.
	label({
		Text = letter,
		TextColor3 = color,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.7),
		Size = UDim2.fromScale(0.4, 0.2),
	}).Parent =
		holder
end

-- A standard 52-card deck card (Hot Streak): rank 2-14 + 20 * suit. A clean modern face:
-- bold rank and suit top-left, one big suit in the middle, a small upside-down index
-- bottom-right, a faint suit-coloured inner frame. 8s (wild) get a purple frame and "WILD".
local HEAVY = Font.fromName("Montserrat", Enum.FontWeight.Heavy)
local CLEAN_RED = Color3.fromRGB(226, 46, 70)
local CLEAN_BLACK = Color3.fromRGB(26, 24, 34)

function PlayingCard.standard(holder: GuiObject, card: number)
	local rank = card % 20
	local suit = card // 20 + 1
	local letters = { [11] = "J", [12] = "Q", [13] = "K", [14] = "A" }
	local letter = letters[rank] or tostring(rank)
	local wild = rank == 8
	local color = if suit == 2 or suit == 3 then CLEAN_RED else CLEAN_BLACK
	holder.BackgroundColor3 = Color3.fromRGB(252, 250, 246)
	holder.BackgroundTransparency = 0
	if not holder:FindFirstChildOfClass("UICorner") then
		Create("UICorner", { CornerRadius = UDim.new(0.1, 0), Parent = holder })
	end
	local function text(props)
		return Create("TextLabel", {
			BackgroundTransparency = 1,
			TextScaled = true,
			FontFace = HEAVY,
			TextColor3 = props.TextColor3 or color,
			Text = props.Text,
			AnchorPoint = props.AnchorPoint or Vector2.zero,
			Position = props.Position,
			Size = props.Size,
			Rotation = props.Rotation or 0,
			TextTransparency = props.TextTransparency or 0,
			ZIndex = 2,
			Parent = holder,
		})
	end
	-- Inner frame.
	Create("Frame", {
		Name = "Inner",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -8, 1, -8),
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(0.08, 0) }),
			Create("UIStroke", {
				Color = if wild then Color3.fromRGB(150, 100, 255) else color,
				Thickness = if wild then 2 else 1,
				Transparency = if wild then 0.1 else 0.82,
			}),
		},
		Parent = holder,
	})
	text({ Text = letter, Position = UDim2.fromScale(0.08, 0.05), Size = UDim2.fromScale(0.36, 0.2) })
	text({ Text = SUITS[suit], Position = UDim2.fromScale(0.1, 0.24), Size = UDim2.fromScale(0.26, 0.15) })
	text({
		Text = SUITS[suit],
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.56, 0.58),
		Size = UDim2.fromScale(0.62, 0.42),
	})
	text({
		Text = letter,
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.fromScale(0.94, 0.96),
		Size = UDim2.fromScale(0.24, 0.13),
		Rotation = 180,
		TextTransparency = 0.25,
	})
	if wild then
		text({
			Text = "WILD",
			TextColor3 = Color3.fromRGB(130, 80, 240),
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.56, 0.08),
			Size = UDim2.fromScale(0.4, 0.1),
		})
	end
end

function PlayingCard.back(holder: GuiObject)
	holder.BackgroundColor3 = Theme.Color.PurpleDeep
	holder.BackgroundTransparency = 0
	Create("UICorner", { CornerRadius = UDim.new(0.1, 0), Parent = holder })
	Create("UIStroke", { Color = Theme.Color.Gold, Thickness = 2, Parent = holder })
	local inner = Create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.78, 0.84),
		Parent = holder,
	})
	Create("UICorner", { CornerRadius = UDim.new(0.08, 0), Parent = inner })
	Create("UIStroke", { Color = Theme.Color.Gold, Thickness = 1, Transparency = 0.4, Parent = inner })
	label({
		Text = "♛",
		TextColor3 = Theme.Color.Gold,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.6, 0.4),
	}).Parent =
		inner
end

-- A card-sized Frame for UI lists.
function PlayingCard.new(card: number?, width: number, order: number?): Frame
	local frame = Create("Frame", {
		Name = "Card",
		Size = UDim2.fromOffset(width, math.floor(width * 1.4)),
		LayoutOrder = order or 0,
	})
	if card then
		PlayingCard.face(frame, card)
	else
		PlayingCard.back(frame)
	end
	return frame
end

return PlayingCard
