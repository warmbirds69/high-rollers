--!strict
-- The games the room's table can host, in the order the game picker shows them. To add a
-- game: give it a line here and a starter in server room/GameService.

local Assets = require(script.Parent.Assets)

export type Game = {
	id: string,
	name: string,
	how: string, -- one very short instruction, under the picture
	picture: number, -- image asset id (0 = show `art` instead)
	art: string, -- colour icon (Icons.luau ART)
}

local list: { Game } = {
	{
		id = "StopTheBall",
		name = "Stop the Ball",
		how = "Tap once to stop your ball on the gold line. The furthest balls are out.",
		picture = Assets.GameStopTheBall,
		art = "star",
	},
	{
		id = "CalledBluff",
		name = "Called Bluff",
		how = "Claim what cards are out there, or call the last player's bluff.",
		picture = Assets.GameCalledBluff,
		art = "cards",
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
