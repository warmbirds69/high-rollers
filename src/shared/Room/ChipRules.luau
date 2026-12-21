--!strict
-- Table Chips (Milestone 9): a room-session currency. Pure rules, unit-tested.
--   * Chips are only ever EARNED from fixed rewards and SPENT in the chip shop.
--     Nothing ever stakes chips on an outcome (that would be gambling), and they
--     can't be bought, given away or turned into Credits.
--   * The balance lives in the room server's memory and ends when the player leaves.

local ChipRules = {}

ChipRules.START = 100 -- on arrival, once per session
ChipRules.STUDIO_START = 50000 -- Studio test sessions only (RunService:IsStudio), never live
ChipRules.TICK_SECONDS = 120 -- time rewards are paid every 2 minutes
ChipRules.TIME = 10 -- for being in the room
ChipRules.TABLE_BONUS = 5 -- extra for sitting at the table
ChipRules.ACTIVE_BONUS = 5 -- extra for talking or chatting during the last tick
ChipRules.HOURLY_CAP = 300 -- most time/table/activity chips per hour
ChipRules.HOST_EVERY = 300 -- host bonus every 5 minutes while others are in the room
ChipRules.HOST_BONUS = 20
ChipRules.HOST_CAP = 120 -- most host chips per hour
ChipRules.WINDOW = 3600

-- Chip towers: one chip piece per CHIPS_PER_PIECE chips, TOWER_HEIGHT pieces a tower.
ChipRules.CHIPS_PER_PIECE = 10
ChipRules.TOWER_HEIGHT = 40
ChipRules.MAX_TOWERS = 8

export type Earner = { windowStart: number, earned: number, hostEarned: number }

function ChipRules.newEarner(now: number): Earner
	return { windowStart = now, earned = 0, hostEarned = 0 }
end

-- How much of `amount` may be paid now under the hourly caps ("time" or "host"),
-- and records it. Returns the chips actually granted (0..amount).
function ChipRules.grant(earner: Earner, amount: number, now: number, kind: "time" | "host"): number
	if now - earner.windowStart >= ChipRules.WINDOW then
		earner.windowStart = now
		earner.earned = 0
		earner.hostEarned = 0
	end
	if kind == "host" then
		local granted = math.clamp(ChipRules.HOST_CAP - earner.hostEarned, 0, amount)
		earner.hostEarned += granted
		return granted
	end
	local granted = math.clamp(ChipRules.HOURLY_CAP - earner.earned, 0, amount)
	earner.earned += granted
	return granted
end

-- The time reward for one tick.
function ChipRules.tickReward(atTable: boolean, wasActive: boolean): number
	return ChipRules.TIME
		+ (if atTable then ChipRules.TABLE_BONUS else 0)
		+ (if wasActive then ChipRules.ACTIVE_BONUS else 0)
end

-- Tower heights (in chip pieces) for a balance, left to right. Any balance above zero
-- shows at least one chip; the display stops growing at MAX_TOWERS full towers.
function ChipRules.towers(balance: number): { number }
	if balance <= 0 then
		return {}
	end
	local pieces = math.max(1, math.floor(balance / ChipRules.CHIPS_PER_PIECE))
	pieces = math.min(pieces, ChipRules.TOWER_HEIGHT * ChipRules.MAX_TOWERS)
	local result = {}
	while pieces > 0 do
		local height = math.min(pieces, ChipRules.TOWER_HEIGHT)
		table.insert(result, height)
		pieces -= height
	end
	return result
end

-- "1,250"
function ChipRules.format(n: number): string
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (formatted:gsub("^,", ""))
end

return table.freeze(ChipRules)
