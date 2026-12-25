--!strict
-- Live list of public rooms per activity, for the Lounge's browser.
-- One MemoryStore sorted map per activity: HR_RoomIndex_v1_<activityId>,
-- key = privateServerId, sort key = player count (busiest first).
-- Room servers publish every HEARTBEAT seconds with a TTL of ENTRY_TTL, so a room
-- that stops reporting (crash, shutdown) drops off on its own.

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ServerList = require(ReplicatedStorage.Shared.Room.ServerList)
local Log = require(ReplicatedStorage.Shared.Util.Log)

local RoomIndex = {}

RoomIndex.HEARTBEAT = 30
RoomIndex.ENTRY_TTL = 90
RoomIndex.MAX_LISTED = 100

-- What a client may see about a room. Never includes the access code.
export type Entry = {
	id: string, -- privateServerId
	name: string,
	environmentId: string,
	activityId: string,
	hostUserId: number,
	hostName: string,
	players: number,
	maxPlayers: number,
	updatedAt: number,
	-- Added 2026-12-25: missing while a room still runs an older version.
	hostDisplayName: string?,
	createdAt: number?,
	game: string?, -- Config/Games id of the running game, "" when the table is free
	language: string?, -- the host's, see Room/ServerList
	guests: { number }?, -- user ids of a few players besides the host
	countries: { ServerList.Country }?, -- totals only, never who is from where
}

local maps: { [string]: MemoryStoreSortedMap } = {}

local function mapFor(activityId: string): MemoryStoreSortedMap
	local map = maps[activityId]
	if not map then
		map = MemoryStoreService:GetSortedMap(`HR_RoomIndex_v1_{activityId}`)
		maps[activityId] = map
	end
	return map
end

function RoomIndex.publish(entry: Entry): boolean
	local ok, err = pcall(function()
		mapFor(entry.activityId):SetAsync(entry.id, entry, RoomIndex.ENTRY_TTL, entry.players)
	end)
	if not ok then
		Log.warn("RoomIndex", `publish failed: {tostring(err)}`)
	end
	return ok
end

function RoomIndex.remove(activityId: string, id: string)
	local ok, err = pcall(function()
		mapFor(activityId):RemoveAsync(id)
	end)
	if not ok then
		Log.warn("RoomIndex", `remove failed: {tostring(err)}`)
	end
end

-- Busiest rooms first. nil when MemoryStore could not be read.
function RoomIndex.list(activityId: string): { Entry }?
	local ok, result = pcall(function()
		return mapFor(activityId):GetRangeAsync(Enum.SortDirection.Descending, RoomIndex.MAX_LISTED)
	end)
	if not ok then
		Log.warn("RoomIndex", `list failed: {tostring(result)}`)
		return nil
	end
	local entries: { Entry } = {}
	for _, item in result :: { any } do
		local value = item.value
		if type(value) == "table" and type(value.name) == "string" then
			table.insert(entries, value :: Entry)
		end
	end
	return entries
end

return RoomIndex
