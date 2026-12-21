--!strict
-- Room records in MemoryStore, shared by every server of the experience. Server only:
-- a record holds the reserved server's access code, which must never reach a client.
--
--   HR_RoomRecords_v1  privateServerId -> Record
--   HR_RoomCodes_v1    joinCode        -> privateServerId
--
-- A new record lives for CREATE_TTL so the creator has time to arrive. While the room
-- server runs it refreshes both entries with REFRESH_TTL; when it closes it removes
-- them. A crashed server's entries simply expire.

local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Shared.Util.Log)

local RoomRecords = {}

export type Record = {
	privateServerId: string,
	accessCode: string,
	joinCode: string,
	name: string,
	environmentId: string,
	activityId: string,
	private: boolean,
	hostUserId: number,
	hostName: string,
	createdAt: number,
}

RoomRecords.CREATE_TTL = 30 * 60
RoomRecords.REFRESH_TTL = 15 * 60
RoomRecords.REFRESH_EVERY = 5 * 60

local records = MemoryStoreService:GetHashMap("HR_RoomRecords_v1")
local codes = MemoryStoreService:GetHashMap("HR_RoomCodes_v1")

-- Runs a MemoryStore call with up to 3 attempts. Returns ok and the call's result.
local function attempt<T>(label: string, call: () -> T): (boolean, T?)
	local lastError: any
	for try = 1, 3 do
		local ok, result = pcall(call)
		if ok then
			return true, result
		end
		lastError = result
		task.wait(0.5 * try)
	end
	Log.warn("Rooms", `{label} failed: {tostring(lastError)}`)
	return false, nil
end

-- Reserves a join code for a room. False if the code is already taken (or on error).
function RoomRecords.claimCode(joinCode: string, privateServerId: string): boolean
	local ok, value = attempt("claim code", function()
		return codes:UpdateAsync(joinCode, function(old: any): any
			if old ~= nil then
				return nil -- taken: cancel
			end
			return privateServerId
		end, RoomRecords.CREATE_TTL)
	end)
	return ok and value == privateServerId
end

function RoomRecords.put(record: Record, ttl: number): boolean
	local ok = attempt("save record", function()
		return records:SetAsync(record.privateServerId, record, ttl)
	end)
	return ok
end

function RoomRecords.get(privateServerId: string): Record?
	local ok, value = attempt("read record", function()
		return records:GetAsync(privateServerId)
	end)
	if ok and type(value) == "table" then
		return value :: any
	end
	return nil
end

function RoomRecords.resolveCode(joinCode: string): string?
	local ok, value = attempt("read code", function()
		return codes:GetAsync(joinCode)
	end)
	if ok and type(value) == "string" then
		return value
	end
	return nil
end

-- Keeps a live room's entries from expiring.
function RoomRecords.refresh(record: Record)
	RoomRecords.put(record, RoomRecords.REFRESH_TTL)
	attempt("refresh code", function()
		return codes:SetAsync(record.joinCode, record.privateServerId, RoomRecords.REFRESH_TTL)
	end)
end

function RoomRecords.remove(record: Record)
	attempt("remove record", function()
		return records:RemoveAsync(record.privateServerId)
	end)
	attempt("remove code", function()
		return codes:RemoveAsync(record.joinCode)
	end)
end

return RoomRecords
