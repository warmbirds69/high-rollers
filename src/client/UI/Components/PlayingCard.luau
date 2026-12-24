--!nonstrict
-- A real-looking playing card drawn in UI (the hand, and the 3D cards' SurfaceGuis).
-- Called Bluff cards: rank + 10 * suit (suits ♠ ♥ ♦ ♣), 0 = Joker (wild).
-- Black-and-gold deck with a reflective Sheen band (see PlayingCard.face below).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CalledBluff = require(ReplicatedStorage.Shared.Games.CalledBluff)
local Create = require(script.Parent.Parent.Core.Create)

local PlayingCard = {}

local SUITS = { "♠", "♥", "♦", "♣" }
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

-- The look (ayds 2026-12-24, black-and-gold deck): matte black card, gold serif index
-- top-left and bottom-right, gold pips. Aces carry one big pip; Jacks, Queens and Kings
-- a gold-framed court panel with a crown piece; Jokers a gold star. Backs are black
-- with a dark geometric pattern. Every card has a Sheen layer: a soft light band whose
-- offset the caller moves (PlayingCard.setSheen) so the card looks reflective.
local CARD_BLACK = Color3.fromRGB(18, 18, 21)
local GOLD_TEXT = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 226, 140)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(226, 172, 58)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(176, 122, 30)),
})
local COURT = { [1] = "♞", [2] = "♛", [3] = "♚" } -- Jack, Queen, King

local function gold(props)
	local l = label(props)
	l.TextColor3 = Color3.new(1, 1, 1)
	Create("UIGradient", { Color = GOLD_TEXT, Rotation = 90, Parent = l })
	return l
end

local function base(holder: GuiObject)
	holder.BackgroundColor3 = CARD_BLACK
	holder.BackgroundTransparency = 0
	holder.ClipsDescendants = true
	if not holder:FindFirstChildOfClass("UICorner") then
		Create("UICorner", { CornerRadius = UDim.new(0.07, 0), Parent = holder })
	end
	if not holder:FindFirstChildOfClass("UIStroke") then
		Create("UIStroke", {
			Color = Color3.fromRGB(70, 60, 40),
			Thickness = 1,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			Parent = holder,
		})
	end
	-- A faint top-to-bottom grade so the black isn't flat.
	Create("UIGradient", {
		Name = "Grade",
		Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 190, 196)),
		Rotation = 90,
		Parent = holder,
	})
end

-- The reflective band. PlayingCard.setSheen(holder, x) moves it (-1 .. 1).
function PlayingCard.sheen(holder: GuiObject)
	local band = Create("Frame", {
		Name = "Sheen",
		BackgroundColor3 = Color3.fromRGB(255, 244, 214),
		BackgroundTransparency = 0,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 9,
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(0.07, 0) }),
			Create("UIGradient", {
				Name = "Band",
				Rotation = 25,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.38, 1),
					NumberSequenceKeypoint.new(0.47, 0.86),
					NumberSequenceKeypoint.new(0.5, 0.78),
					NumberSequenceKeypoint.new(0.53, 0.86),
					NumberSequenceKeypoint.new(0.62, 1),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Offset = Vector2.new(-0.6, 0),
			}),
		},
		Parent = holder,
	})
	return band
end

function PlayingCard.setSheen(holder: Instance, x: number)
	local band = holder:FindFirstChild("Sheen", true)
	local gradient = band and band:FindFirstChild("Band")
	if gradient then
		(gradient :: UIGradient).Offset = Vector2.new(math.clamp(x, -1.2, 1.2), 0)
	end
end

-- Fills `holder` (any size, card aspect 5:7 looks best) with the card's face.
function PlayingCard.face(holder: GuiObject, card: number)
	local rank = CalledBluff.rankOf(card)
	base(holder)
	if rank == CalledBluff.WILD then
		gold({
			Text = "★",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.44),
			Size = UDim2.fromScale(0.66, 0.44),
		}).Parent =
			holder
		gold({
			Text = "JOKER",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.8),
			Size = UDim2.fromScale(0.74, 0.14),
		}).Parent =
			holder
		PlayingCard.sheen(holder)
		return
	end
	PlayingCard.drawFace(holder, CalledBluff.RANK_LETTERS[rank], CalledBluff.suitOf(card), COURT[rank])
	PlayingCard.sheen(holder)
end

-- A black-and-gold face: `letter` (A, K, Q, J...) and suit 0-3 (♠ ♥ ♦ ♣). `court` is the
-- crown piece for J/Q/K (nil = a big pip, like an Ace).
function PlayingCard.drawFace(holder: GuiObject, letter: string, suitIndex: number, court: string?)
	base(holder)
	local suit = SUITS[suitIndex + 1]
	local function index(corner: boolean)
		local frame = Create("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = if corner then Vector2.new(1, 1) else Vector2.zero,
			Position = if corner then UDim2.fromScale(0.96, 0.97) else UDim2.fromScale(0.04, 0.03),
			Size = UDim2.fromScale(0.24, 0.3),
			Rotation = if corner then 180 else 0,
			ZIndex = 3,
			Parent = holder,
		})
		gold({ Text = letter, Size = UDim2.fromScale(1, 0.58), ZIndex = 3 }).Parent = frame
		gold({
			Text = suit,
			Position = UDim2.fromScale(0.1, 0.56),
			Size = UDim2.fromScale(0.8, 0.4),
			ZIndex = 3,
		}).Parent =
			frame
	end
	index(false)
	index(true)
	if court then
		-- The court panel: a gold frame with the crown piece and two pips.
		local panel = Create("Frame", {
			BackgroundColor3 = Color3.fromRGB(28, 26, 22),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.56, 0.66),
			ZIndex = 2,
			Children = {
				Create("UIStroke", { Color = Color3.fromRGB(214, 164, 56), Thickness = 1.5 }),
			},
			Parent = holder,
		})
		gold({
			Text = court,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.86, 0.56),
			ZIndex = 3,
		}).Parent =
			panel
		gold({
			Text = suit,
			Position = UDim2.fromScale(0.06, 0.03),
			Size = UDim2.fromScale(0.3, 0.2),
			ZIndex = 3,
		}).Parent =
			panel
		gold({
			Text = suit,
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.fromScale(0.94, 0.97),
			Size = UDim2.fromScale(0.3, 0.2),
			Rotation = 180,
			ZIndex = 3,
		}).Parent =
			panel
	else
		gold({
			Text = suit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.42, 0.3),
			ZIndex = 3,
		}).Parent =
			holder
	end
end

-- A standard 52-card deck card: rank 2-14 + 20 * suit (kept for other table games).
function PlayingCard.standard(holder: GuiObject, card: number)
	local rank = card % 20
	local letters = { [11] = "J", [12] = "Q", [13] = "K", [14] = "A" }
	local courts = { [11] = "♞", [12] = "♛", [13] = "♚" }
	PlayingCard.drawFace(holder, letters[rank] or tostring(rank), card // 20, courts[rank])
	PlayingCard.sheen(holder)
end

function PlayingCard.back(holder: GuiObject)
	base(holder)
	-- A dark geometric pattern, as one block of glyphs (cheap on 3D cards too).
	local rows = {}
	for r = 1, 9 do
		rows[r] = if r % 2 == 0 then "⬡⬢⬡⬢⬡⬢" else "⬢⬡⬢⬡⬢⬡"
	end
	label({
		Text = table.concat(rows, "\n"),
		TextColor3 = Color3.fromRGB(52, 52, 58),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.08, 1.06),
		Rotation = 0,
		ZIndex = 2,
	}).Parent =
		holder
	-- A thin dark-gold frame.
	Create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.88, 0.91),
		ZIndex = 3,
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(0.05, 0) }),
			Create("UIStroke", { Color = Color3.fromRGB(150, 112, 40), Thickness = 1, Transparency = 0.35 }),
		},
		Parent = holder,
	})
	PlayingCard.sheen(holder)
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
