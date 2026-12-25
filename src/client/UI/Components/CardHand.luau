--!nonstrict
-- A hand of cards at the bottom centre of the screen, a little fanned: your own, face up, or
-- the backs of someone else's. Cards can be tapped, or picked with the 1 to 5 keys.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local CardDecks = require(ReplicatedStorage.Shared.Config.CardDecks)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Layers = require(script.Parent.Parent.Core.Layers)
local PlayingCard = require(script.Parent.PlayingCard)

local CardHand = {}

local CARD_W = 84
local CARD_H = math.floor(CARD_W * 1.4)
local STEP = 66 -- between two cards; they overlap, and their letters stay in sight
local UP = 24 -- how far a card is pushed up
local SLIDE = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five }

CardHand.HEIGHT = CARD_H + 10 -- without a card pushed up

export type Look = {
	cards: { number | false }, -- false = face down
	up: number?, -- the card that is pushed up
	mark: number?, -- the card with an edge round it
	markColor: Color3?,
	live: boolean, -- can be tapped
	deck: CardDecks.Look?, -- of whoever holds the cards; nil = the room's
}

function CardHand.width(count: number): number
	return CARD_W + math.max(count - 1, 0) * STEP
end

-- `onPress` gets the number of the card.
function CardHand.new(name: string, parent: Instance, onPress: (number) -> ())
	local root = Create("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -Theme.Space.M),
		Size = UDim2.fromOffset(CARD_W, CARD_H),
		Visible = false,
		Parent = parent,
	})
	Layers.applyScale(root)

	local buttons = {}
	local drawn = "" -- the cards the buttons were made for
	local drawnDeck: CardDecks.Look? = nil
	local live, keysOn = false, false

	local function press(i: number)
		if live and buttons[i] then
			onPress(i)
		end
	end

	local function setKeys(on: boolean)
		if on == keysOn then
			return
		end
		keysOn = on
		for i, key in KEYS do
			local action = `HR_{name}{i}`
			if on then
				ContextActionService:BindActionAtPriority(action, function(_, inputState)
					if inputState == Enum.UserInputState.Begin then
						press(i)
					end
					return Enum.ContextActionResult.Sink
				end, false, 3000, key)
			else
				ContextActionService:UnbindAction(action)
			end
		end
	end

	local function rebuild(cards: { number | false }, deck: CardDecks.Look?)
		for _, b in buttons do
			b.button:Destroy()
		end
		buttons = {}
		for i, card in cards do
			local face = PlayingCard.new(if card then card else nil, CARD_W, nil, deck)
			local edge = Create("UIStroke", {
				Thickness = 4,
				Enabled = false,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			})
			local button = Create("TextButton", {
				Name = `Card{i}`,
				Text = "",
				AutoButtonColor = false,
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 1),
				Size = UDim2.fromOffset(CARD_W, CARD_H),
				Position = UDim2.new(0.5, 0, 1, 40), -- they rise into place
				ZIndex = i,
				Children = { Create("UICorner", { CornerRadius = UDim.new(0.09, 0) }), face, edge },
				Parent = root,
			})
			button.MouseButton1Down:Connect(function()
				press(i)
			end)
			buttons[i] = { button = button, edge = edge }
		end
	end

	local self = { root = root }

	function self.show(look: Look)
		local key = table.concat(
			(function()
				local out = {}
				for i, card in look.cards do
					out[i] = tostring(card)
				end
				return out
			end)(),
			","
		)
		if key ~= drawn or look.deck ~= drawnDeck then
			drawn, drawnDeck = key, look.deck
			rebuild(look.cards, look.deck)
		end
		live = look.live
		root.Visible = #look.cards > 0
		root.Size = UDim2.fromOffset(CardHand.width(#look.cards), CARD_H)
		setKeys(live and root.Visible)
		local middle = (#buttons + 1) / 2
		for i, b in buttons do
			local off = i - middle
			TweenService
				:Create(b.button, SLIDE, {
					Position = UDim2.new(
						0.5,
						off * STEP,
						1,
						off * off * 2 - (if look.up == i then UP else 0)
					),
					Rotation = off * 3,
				})
				:Play()
			b.edge.Enabled = look.mark == i
			b.edge.Color = look.markColor or Color3.new(1, 1, 1)
		end
	end

	function self.hide()
		live = false
		root.Visible = false
		setKeys(false)
	end

	return self
end

return CardHand
