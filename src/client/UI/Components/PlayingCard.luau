--!nonstrict
-- A real-looking playing card drawn in UI (the hand, and the 3D cards' SurfaceGuis).
-- The cards of Don't Get the Joker: rank + 10 * suit (suits ♠ ♥ ♦ ♣), 0 = the Joker.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RoomThemes = require(ReplicatedStorage.Shared.Config.RoomThemes)
local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Joker = require(ReplicatedStorage.Shared.Games.Joker)
local Create = require(script.Parent.Parent.Core.Create)
local Icons = require(script.Parent.Parent.Core.Icons)

local PlayingCard = {}

local SUITS = { "♠", "♥", "♦", "♣" }
local SUIT_ART = { "spade", "heart", "diamond", "club" }
local COURT = { [1] = "jack", [2] = "queen", [3] = "king" }

-- Where a room's own card art (Config/RoomThemes art, tools/card-art) keeps each picture.
local ROOM_ART: { [string]: Rect } = {
	back = Rect.new(0, 0, 420, 588),
	spade = Rect.new(440, 4, 568, 132),
	heart = Rect.new(580, 4, 708, 132),
	diamond = Rect.new(720, 4, 848, 132),
	club = Rect.new(860, 4, 988, 132),
	emblem = Rect.new(440, 160, 696, 416), -- white, for tinting
	jack = Rect.new(0, 640, 256, 972),
	queen = Rect.new(256, 640, 512, 972),
	king = Rect.new(512, 640, 768, 972),
	joker = Rect.new(768, 640, 1024, 972),
}

-- The look: a black card with a gold rim and thick dark outline, a big gold letter in two
-- corners with its suit under it (spades and clubs gold, hearts and diamonds purple). Aces
-- carry one big pip; Jacks, Queens, Kings and Jokers a portrait. Backs are purple with a
-- gold crown. Rooms can have their own colours and art (Config/RoomThemes). Every card has a Sheen layer: a soft light band whose offset the caller
-- moves (PlayingCard.setSheen) so the card looks reflective.
-- Strokes are sized relative to the card, so the 3D cards on the table match the hand.
--
-- Everything below that draws a card takes the `look` to draw it in: a player's own deck
-- (Config/CardDecks), or nil for the room's.
type Look = RoomThemes.Cards

local function style(look: Look?): Look
	return look or RoomThemes.current().cards
end

-- Puts one picture on `image`: the room's own if it has art, otherwise the HUD icon.
local function applyArt(image: ImageLabel, name: string, look: Look?)
	local sheet = style(look).art
	local rect = ROOM_ART[name]
	if sheet == 0 or not rect then
		Icons.applyArt(image, name)
		return
	end
	image.Image = `rbxassetid://{sheet}`
	image.ImageRectOffset = rect.Min
	image.ImageRectSize = Vector2.new(rect.Width, rect.Height)
	image.ScaleType = Enum.ScaleType.Fit
end

local function label(props, look: Look?)
	return Create("TextLabel", {
		BackgroundTransparency = 1,
		TextScaled = true,
		FontFace = style(look).font,
		Text = props.Text,
		TextColor3 = props.TextColor3 or Color3.new(1, 1, 1),
		AnchorPoint = props.AnchorPoint,
		Position = props.Position,
		Size = props.Size,
		ZIndex = props.ZIndex or 3,
	})
end

local function gold(props, look: Look?)
	local l = label(props, look)
	Create("UIGradient", { Color = style(look).letters, Rotation = 90, Parent = l })
	return l
end

local function scaledStroke(
	name: string,
	color: Color3,
	thickness: number,
	position: Enum.BorderStrokePosition
)
	return Create("UIStroke", {
		Name = name,
		Color = color,
		StrokeSizingMode = Enum.StrokeSizingMode.ScaledSize,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		BorderStrokePosition = position,
	})
end

local function base(holder: GuiObject, fill: Color3?, deck: Look?)
	local look = style(deck)
	holder.BackgroundColor3 = fill or look.fill
	holder.BackgroundTransparency = 0
	holder.ClipsDescendants = true
	if holder:FindFirstChild("Edge") then
		return
	end
	Create("UICorner", { CornerRadius = UDim.new(0.09, 0), Parent = holder })
	scaledStroke("Edge", look.edge, 0.035, Enum.BorderStrokePosition.Outer).Parent = holder
	scaledStroke("Rim", look.rim, 0.028, Enum.BorderStrokePosition.Inner).Parent = holder
	-- A top-to-bottom grade so the fill isn't flat.
	Create("UIGradient", {
		Name = "Grade",
		Color = ColorSequence.new(Color3.new(1, 1, 1), fill and look.backShade or look.shade),
		Rotation = 90,
		Parent = holder,
	})
end

-- The suit symbol: art once it's uploaded, otherwise a text symbol.
local function pip(suitIndex: number, props, look: Look?)
	if Icons.hasArt() then
		local image = Create("ImageLabel", { BackgroundTransparency = 1, ZIndex = 3 })
		applyArt(image, SUIT_ART[suitIndex + 1], look)
		for key, value in props do
			image[key] = value
		end
		return image
	end
	props.Text = SUITS[suitIndex + 1]
	props.TextColor3 = style(look).suits[suitIndex + 1]
	return label(props, look)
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
			Create("UICorner", { CornerRadius = UDim.new(0.09, 0) }),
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

-- A portrait standing on the card's bottom rim; without art, a big letter.
local function portrait(holder: GuiObject, name: string, fallback: string, look: Look?)
	if Icons.hasArt() then
		local image = Create("ImageLabel", {
			Name = "Portrait",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.54, 0.55),
			Size = UDim2.fromScale(0.72, 0.68),
			ZIndex = 2,
			Parent = holder,
		})
		applyArt(image, name, look)
	else
		gold({
			Text = fallback,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.52),
			Size = UDim2.fromScale(0.6, 0.42),
			ZIndex = 2,
		}, look).Parent =
			holder
	end
end

-- Fills `holder` (any size, card aspect 5:7 looks best) with the card's face.
function PlayingCard.face(holder: GuiObject, card: number, look: Look?)
	if card == Joker.JOKER then
		base(holder, nil, look)
		portrait(holder, "joker", "★", look)
		gold({
			Text = "JOKER",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(0.5, 0.06),
			Size = UDim2.fromScale(0.78, 0.15),
		}, look).Parent =
			holder
		PlayingCard.sheen(holder)
		return
	end
	local rank = Joker.rankOf(card)
	PlayingCard.drawFace(holder, Joker.RANK_LETTERS[rank], Joker.suitOf(card), COURT[rank], look)
	PlayingCard.sheen(holder)
end

-- `letter` (A, K, Q, J...) and suit 0-3 (♠ ♥ ♦ ♣). `court` is the portrait for J/Q/K
-- (nil = a big pip, like an Ace).
function PlayingCard.drawFace(
	holder: GuiObject,
	letter: string,
	suitIndex: number,
	court: string?,
	look: Look?
)
	base(holder, nil, look)
	local function index(corner: boolean)
		Create("Frame", {
			Name = "Index",
			BackgroundTransparency = 1,
			AnchorPoint = if corner then Vector2.new(1, 1) else Vector2.zero,
			Position = if corner then UDim2.fromScale(0.94, 0.96) else UDim2.fromScale(0.06, 0.04),
			Size = UDim2.fromScale(0.28, 0.36),
			Rotation = if corner then 180 else 0,
			ZIndex = 3,
			Children = {
				gold({ Text = letter, Size = UDim2.fromScale(1, 0.62) }, look),
				pip(suitIndex, {
					Position = UDim2.fromScale(0.18, 0.62),
					Size = UDim2.fromScale(0.64, 0.36),
				}, look),
			},
			Parent = holder,
		})
	end
	index(false)
	if court then
		portrait(holder, court, letter, look)
	else
		index(true)
		pip(suitIndex, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.52, 0.38),
		}, look).Parent =
			holder
	end
end

-- A standard 52-card deck card: rank 2-14 + 20 * suit (kept for other table games).
function PlayingCard.standard(holder: GuiObject, card: number)
	local rank = card % 20
	local letters = { [11] = "J", [12] = "Q", [13] = "K", [14] = "A" }
	local courts = { [11] = "jack", [12] = "queen", [13] = "king" }
	PlayingCard.drawFace(holder, letters[rank] or tostring(rank), card // 20, courts[rank])
	PlayingCard.sheen(holder)
end

-- A Dealer's Run card: just a number, big enough to read from across the room.
function PlayingCard.number(holder: GuiObject, value: number, look: Look?)
	base(holder, nil, look)
	gold({
		Text = tostring(value),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.84, 0.62),
	}, look).Parent =
		holder
	for _, corner in { false, true } do
		gold({
			Text = tostring(value),
			AnchorPoint = if corner then Vector2.new(1, 1) else Vector2.zero,
			Position = if corner then UDim2.fromScale(0.93, 0.965) else UDim2.fromScale(0.07, 0.035),
			Size = UDim2.fromScale(0.24, 0.14),
		}, look).Parent =
			holder
	end
	PlayingCard.sheen(holder)
end

-- A card with one word on it (STAY, LEAVE). In a player's own deck it keeps the look of that
-- deck's back, picture included, with the word on a band under it.
function PlayingCard.word(holder: GuiObject, text: string, fill: Color3, look: Look?)
	if not look then
		base(holder, fill)
		label({
			Text = text,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.86, 0.34),
		}).Parent =
			holder
		return
	end
	PlayingCard.back(holder, look)
	Create("Frame", {
		Name = "Word",
		BackgroundColor3 = fill,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.95),
		Size = UDim2.fromScale(0.92, 0.32),
		ZIndex = 4,
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(0.16, 0) }),
			scaledStroke("Trim", look.edge, 0.08, Enum.BorderStrokePosition.Outer),
			label({
				Text = text,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(0.94, 0.94),
				ZIndex = 5,
			}),
		},
		Parent = holder,
	})
end

-- A card that stands for a player: their picture with their name under it. An AI player
-- (no `userId`) is Mr. Robot, as in the seats; that picture shows all of him, so only his
-- head and chest are used.
local ROBOT = "rbxthumb://type=BundleThumbnail&id=279&w=420&h=420"
function PlayingCard.player(holder: GuiObject, name: string, userId: number?, look: Look?)
	base(holder, nil, look)
	local picture = Create("ImageLabel", {
		Name = "Picture",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.07),
		Size = UDim2.fromScale(0.86, 0.614),
		Image = if userId then `rbxthumb://type=AvatarHeadShot&id={userId}&w=150&h=150` else ROBOT,
		ZIndex = 3,
		Parent = holder,
	})
	if not userId then
		picture.ImageRectOffset = Vector2.new(143, 95)
		picture.ImageRectSize = Vector2.new(130, 130)
	end
	-- White, or the letters' colour on a light card.
	local _, _, brightness = style(look).fill:ToHSV()
	label({
		Text = name,
		TextColor3 = if brightness > 0.6 then style(look).letters.Keypoints[1].Value else nil,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 0.95),
		Size = UDim2.fromScale(0.86, 0.24),
	}, look).Parent =
		holder
end

-- The room's emblem (palm, wings, anchor) in one colour. Only for rooms with card art.
function PlayingCard.emblem(image: ImageLabel, tint: Color3)
	applyArt(image, "emblem")
	image.ImageColor3 = tint
end

function PlayingCard.back(holder: GuiObject, deck: Look?)
	local look = style(deck)
	base(holder, look.back, deck)
	if look.picture then
		-- The player's own picture, filling a gold frame.
		Create("ImageLabel", {
			Name = "Art",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.82, 0.87),
			Image = PictureRules.thumb(look.picture),
			ScaleType = Enum.ScaleType.Crop,
			ZIndex = 2,
			Children = {
				Create("UICorner", { CornerRadius = UDim.new(0.05, 0) }),
				scaledStroke("Trim", Theme.Color.GoldBright, 0.03, Enum.BorderStrokePosition.Outer),
			},
			Parent = holder,
		})
		PlayingCard.sheen(holder)
		return
	end
	if look.art ~= 0 then
		local picture = Create("ImageLabel", {
			Name = "Art",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.9, 0.93),
			ZIndex = 2,
			Children = { Create("UICorner", { CornerRadius = UDim.new(0.06, 0) }) },
			Parent = holder,
		})
		applyArt(picture, "back", deck)
		picture.ScaleType = Enum.ScaleType.Stretch
		PlayingCard.sheen(holder)
		return
	end
	-- An inner gold frame and a turned square behind the crown.
	Create("Frame", {
		Name = "Frame",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.78, 0.84),
		ZIndex = 2,
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(0.07, 0) }),
			scaledStroke("Trim", Theme.Color.Gold, 0.02, Enum.BorderStrokePosition.Inner),
		},
		Parent = holder,
	})
	Create("Frame", {
		Name = "Diamond",
		BackgroundColor3 = Theme.Color.PurpleDeep,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.46, 0.46),
		SizeConstraint = Enum.SizeConstraint.RelativeXX,
		Rotation = 45,
		ZIndex = 2,
		Children = {
			Create("UICorner", { CornerRadius = UDim.new(0.12, 0) }),
			scaledStroke("Trim", Theme.Color.Gold, 0.05, Enum.BorderStrokePosition.Inner),
		},
		Parent = holder,
	})
	if Icons.hasArt() then
		local crown = Create("ImageLabel", {
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.42, 0.42),
			SizeConstraint = Enum.SizeConstraint.RelativeXX,
			ZIndex = 3,
			Parent = holder,
		})
		Icons.applyArt(crown, "crown")
	end
	PlayingCard.sheen(holder)
end

-- A card-sized Frame for UI lists.
function PlayingCard.new(card: number?, width: number, order: number?, look: Look?): Frame
	local frame = Create("Frame", {
		Name = "Card",
		Size = UDim2.fromOffset(width, math.floor(width * 1.4)),
		LayoutOrder = order or 0,
	})
	if card then
		PlayingCard.face(frame, card, look)
	else
		PlayingCard.back(frame, look)
	end
	return frame
end

return PlayingCard
