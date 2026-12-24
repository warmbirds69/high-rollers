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

-- Chip towers count like real chips: the balance is paid out in denominations (largest
-- first), each denomination in its own towers of up to TOWER_HEIGHT chips. Spending
-- takes real chips away (and breaks bigger chips into change), so the stack always
-- adds up to the balance. Very large balances stop growing at MAX_PIECES chips.
ChipRules.DENOMINATIONS = table.freeze({ 1000, 500, 100, 25, 5, 1 })
ChipRules.TOWER_HEIGHT = 10 -- low enough to see the table and the players over them
ChipRules.MAX_PIECES = 120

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

export type Tower = { value: number, count: number }

-- The towers for a balance, largest chips first: { {value = 1000, count = 20}, ... }.
function ChipRules.towers(balance: number): { Tower }
	local result: { Tower } = {}
	local left = math.max(0, math.floor(balance))
	local pieces = 0
	for _, value in ChipRules.DENOMINATIONS do
		local count = math.min(left // value, ChipRules.MAX_PIECES - pieces)
		left -= count * value
		pieces += count
		while count > 0 do
			local height = math.min(count, ChipRules.TOWER_HEIGHT)
			table.insert(result, { value = value, count = height })
			count -= height
		end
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
