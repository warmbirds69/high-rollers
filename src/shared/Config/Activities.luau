--!strict
-- Activities a room can host. Rooms (environments) and activities are separate:
-- an activity lists the rooms it can run in. The flagship games join this list from
-- Milestone 10 (Called Bluff first), each with its own server module.

export type Activity = {
	id: string,
	displayName: string,
	description: string,
	art: string, -- colour icon (Icons.luau ART) used on the Games screen
	environments: { string },
}

local Activities: { [string]: Activity } = {
	LoungeTalk = table.freeze({
		id = "LoungeTalk",
		displayName = "Lounge Talk",
		description = "Hang out and talk at the table.",
		art = "chat",
		environments = table.freeze({ "GoldRoom", "Yacht", "SkyJet", "Rooftop" }),
	}),
}

return table.freeze({
	byId = table.freeze(Activities),
	default = "LoungeTalk",
})
