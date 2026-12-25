--!strict
-- Decks of cards players can equip (SessionShop category "cards"). A deck replaces the
-- room's look (Config/RoomThemes) on that player's own cards, in every game and on every map.
-- Cards nobody holds, such as the dealer's, keep the room's look.
--
-- A deck must never tell a face-down card from another: a card always wears the deck of
-- whoever holds it now, so all the cards of one hand have the same back.
--
-- With both passes a player can put a picture on the back of the Gold Deck (server
-- CardPictures). The client is told only of the pictures it may show, and keeps them here.

local Players = game:GetService("Players")

local Assets = require(script.Parent.Assets)
local RoomThemes = require(script.Parent.RoomThemes)
local SessionShop = require(script.Parent.SessionShop)
local Signal = require(script.Parent.Parent.Util.Signal)

export type Look = RoomThemes.Cards

local CardDecks = {}

CardDecks.ATTRIBUTE = SessionShop.ATTRIBUTE.cards

local looks: { [string]: Look } = {
	-- The VIP pass's: polished gold with black letters, red hearts and diamonds.
	cards_vipgold = {
		-- Darker than it looks: the lamps over the table brighten it, and the red glow on a
		-- losing card has to show.
		fill = Color3.fromHex("#d99f36"),
		shade = Color3.new(0.9, 0.8, 0.62),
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

-- A picture was put on a deck or taken off.
CardDecks.Changed = Signal.new() :: Signal.Signal<>

local pictures: { [number]: number } = {} -- UserId -> asset id
local withPicture: { [string]: Look } = {} -- made once each: TableKit.give compares looks

-- `picture`: an asset id for the back.
function CardDecks.get(id: any, picture: number?): Look?
	local look = if type(id) == "string" then looks[id] else nil
	if not look or not picture then
		return look
	end
	local key = `{id} {picture}`
	if not withPicture[key] then
		local own = table.clone(look)
		own.picture = picture
		withPicture[key] = own
	end
	return withPicture[key]
end

function CardDecks.pictureOf(userId: number): number?
	return pictures[userId]
end

function CardDecks.setPictures(list: { { userId: number, image: number } })
	table.clear(pictures)
	for _, entry in list do
		pictures[entry.userId] = entry.image
	end
	CardDecks.Changed:Fire()
end

-- The deck of the player with this UserId; nil = the room's (no deck, an AI player, or gone).
function CardDecks.of(userId: number?): Look?
	local player = if userId then Players:GetPlayerByUserId(userId) else nil
	return if player
		then CardDecks.get(player:GetAttribute(CardDecks.ATTRIBUTE), pictures[player.UserId])
		else nil
end

return table.freeze(CardDecks)
