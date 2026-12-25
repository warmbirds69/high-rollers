--!strict
-- Room environments (the 3D rooms). Activities are separate and can run in any room
-- that supports them (Config/Activities arrives with Milestone 10).
-- mapName is the Model built from assets/maps/<mapName>.rbxm. In a room server it waits in
-- ServerStorage.Maps until MapLoader puts it in Workspace.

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

-- A room without a record (Studio), or with one this version doesn't know, uses this one.
local DEFAULT = "GoldRoom"

-- The rooms people can pick, in the order they are shown.
local ORDER = { "GoldRoom" }

return table.freeze({
	byId = table.freeze(Environments),
	default = DEFAULT,
	order = table.freeze(ORDER),
})
