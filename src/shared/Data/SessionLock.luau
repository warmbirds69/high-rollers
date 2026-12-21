--!strict
-- Session lock rules for saved profiles. Pure, unit-tested with Lune.
--
-- Only one server may own a player's profile at a time. The owning server stamps the
-- lock on load and on every autosave; it clears the lock when the player leaves.
-- When a player teleports (Lounge -> room), the new server may load before the old
-- one has finished its final save. It then waits (HANDOFF_WAIT) for the lock to clear.
-- A lock nobody has refreshed for STALE_SECONDS belongs to a crashed server and is
-- taken over. A server whose lock was taken never writes again (see canSave).

local SessionLock = {}

export type Lock = { jobId: string, placeId: number, at: number }

SessionLock.AUTOSAVE_SECONDS = 60
SessionLock.STALE_SECONDS = 150 -- more than two missed autosaves
SessionLock.HANDOFF_WAIT = 20 -- how long a new server waits for the old one to let go
SessionLock.RETRY_SECONDS = 2

export type Decision = "take" | "wait"

local function isLock(value: any): boolean
	return type(value) == "table" and type(value.jobId) == "string" and type(value.at) == "number"
end

-- Can this server take the profile now?
--   waited: seconds this server has already been waiting for the lock.
function SessionLock.decide(lock: any, myJobId: string, now: number, waited: number): Decision
	if not isLock(lock) then
		return "take"
	end
	if lock.jobId == myJobId then
		return "take"
	end
	if now - lock.at >= SessionLock.STALE_SECONDS then
		return "take"
	end
	if waited >= SessionLock.HANDOFF_WAIT then
		return "take"
	end
	return "wait"
end

-- A save is only written while this server still holds the lock.
function SessionLock.canSave(lock: any, myJobId: string): boolean
	return isLock(lock) and lock.jobId == myJobId
end

function SessionLock.make(myJobId: string, placeId: number, now: number): Lock
	return { jobId = myJobId, placeId = placeId, at = now }
end

return table.freeze(SessionLock)
