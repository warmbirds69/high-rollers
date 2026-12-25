--!strict
-- The games the room's table can host, in the order the game picker shows them. To add a
-- game: give it a line here and a starter in server room/GameService.

local Assets = require(script.Parent.Assets)
local CalledBluff = require(script.Parent.Parent.Games.CalledBluff)
local DealersRun = require(script.Parent.Parent.Games.DealersRun)
local HandsOff = require(script.Parent.Parent.Games.HandsOff)
local Meltdown = require(script.Parent.Parent.Games.Meltdown)

export type Game = {
	id: string,
	name: string,
	how: string, -- one very short instruction, under the picture
	picture: number, -- image asset id (0 = show `art` instead)
	art: string, -- colour icon (Icons.luau ART)
	min: number, -- fewest players, bots included
	max: number, -- most players
	bots: number, -- bots the picker suggests (fewer if more people are at the table)
}

local list: { Game } = {
	{
		id = "DealersRun",
		name = "Dealer's Run",
		how = "The pile grows with every card. Leave with your share before a number repeats.",
		picture = Assets.GameDealersRun,
		art = "cards",
		min = DealersRun.MIN_PLAYERS,
		max = DealersRun.MAX_PLAYERS,
		bots = 8,
	},
	{
		id = "Meltdown",
		name = "Meltdown",
		how = "The pile grows and the reactor melts. Leave with your share before it blows.",
		picture = Assets.GameMeltdown,
		art = "star",
		min = Meltdown.MIN_PLAYERS,
		max = Meltdown.MAX_PLAYERS,
		bots = 8,
	},
	{
		id = "HandsOff",
		name = "Hands Off",
		how = "Secretly grab a pile. It's yours only if nobody else grabs the same one.",
		picture = Assets.GameHandsOff,
		art = "star",
		min = HandsOff.MIN_PLAYERS,
		max = HandsOff.MAX_PLAYERS,
		bots = 8,
	},
	{
		id = "CalledBluff",
		name = "Called Bluff",
		how = "Claim what cards are out there, or call the last player's bluff.",
		picture = Assets.GameCalledBluff,
		art = "cards",
		min = CalledBluff.MIN_PLAYERS,
		max = CalledBluff.MAX_PLAYERS,
		bots = 3,
	},
}

local byId: { [string]: Game } = {}
local ids: { string } = {}
for _, entry in list do
	table.freeze(entry)
	byId[entry.id] = entry
	table.insert(ids, entry.id)
end

return table.freeze({ list = table.freeze(list), byId = table.freeze(byId), ids = table.freeze(ids) })
