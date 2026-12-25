--!strict
-- Decks of cards players can equip (SessionShop category "cards"). A deck replaces the
-- room's look (Config/RoomThemes) on that player's own cards, in every game and on every map.
-- Cards nobody holds, such as the dealer's, keep the room's look.
--
-- A deck must never tell a face-down card from another: a card always wears the deck of
-- whoever holds it now, so all the cards of one hand have the same back.

local Players = game:GetService("Players")

local Assets = require(script.Parent.Assets)
local RoomThemes = require(script.Parent.RoomThemes)
local SessionShop = require(script.Parent.SessionShop)

export type Look = RoomThemes.Cards

local CardDecks = {}

CardDecks.ATTRIBUTE = SessionShop.ATTRIBUTE.cards

local looks: { [string]: Look } = {
	-- The VIP pass's: polished gold with black letters, red hearts and diamonds.
	cards_vipgold = {
		fill = Color3.fromHex("#ffd873"),
		shade = Color3.new(0.9, 0.76, 0.5),
		edge = Color3.fromHex("#1a1108"),
		rim = Color3.fromHex("#fff0b8"),
		letters = ColorSequence.new(Color3.fromHex("#2b1c0c"), Color3.fromHex("#120b05")),
		font = Font.fromName("Merriweather", Enum.FontWeight.Bold),
		suits = {
			Color3.fromHex("#17100a"),
			Color3.fromHex("#a3122f"),
			Color3.fromHex("#a3122f"),
			Color3.fromHex("#17100a"),
		},
		back = Color3.fromHex("#17100a"),
		backShade = Color3.new(1, 1, 1),
		art = Assets.CardsVip,
	},
}

function CardDecks.get(id: any): Look?
	return if type(id) == "string" then looks[id] else nil
end

-- The deck of the player with this UserId; nil = the room's (no deck, an AI player, or gone).
function CardDecks.of(userId: number?): Look?
	local player = if userId then Players:GetPlayerByUserId(userId) else nil
	return if player then CardDecks.get(player:GetAttribute(CardDecks.ATTRIBUTE)) else nil
end

return table.freeze(CardDecks)
