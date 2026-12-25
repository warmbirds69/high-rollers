--!strict
-- Room environments (the 3D rooms). Activities are separate and can run in any room
-- that supports them (Config/Activities arrives with Milestone 10).
-- mapName is the Model under Workspace built from assets/maps/<mapName>.rbxm.

local Assets = require(script.Parent.Assets)

export type Environment = {
	id: string,
	displayName: string,
	mapName: string,
	tableSeats: number,
	audienceSpots: number,
	hostSeat: number,
	picture: number, -- image id shown on Create a room (0 = none yet)
}

local Environments: { [string]: Environment } = {
	GoldRoom = table.freeze({
		id = "GoldRoom",
		displayName = "The Gold Room",
		mapName = "GoldRoom",
		tableSeats = 9,
		audienceSpots = 16,
		hostSeat = 5,
		picture = Assets.RoomGoldRoom,
	}),
}

-- The rooms people can pick (Create a room, Manage server), in this order. Only list a
-- room here once its map is in the project.
local order: { string } = { "GoldRoom" }

-- The menu's backdrop, and any room server without a room record (Studio).
local DEFAULT = "GoldRoom"

return table.freeze({
	byId = table.freeze(Environments),
	order = table.freeze(order),
	default = DEFAULT,
})
