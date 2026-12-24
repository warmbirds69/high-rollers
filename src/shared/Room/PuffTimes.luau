--!strict
-- When the Fart Aura lets one go. The moments look random but come from the player's id and
-- the shared server clock, so every screen shows the same puff at the same time without the
-- server sending anything. Time is cut into windows with one puff somewhere in each.

local PuffTimes = {}

PuffTimes.WINDOW = 40 -- seconds
PuffTimes.EDGE = 5 -- no puff this close to the ends of a window, so two never run together

-- A repeatable number from 0 to 1 for this player and window (plain arithmetic that stays
-- well inside what a number holds exactly, so every device agrees).
local function roll(userId: number, window: number): number
	local seed = (userId % 100003) * 7919 + (window % 100003) * 104729
	seed = (seed % 233280) * 9301 + 49297
	seed = (seed % 233280) * 9301 + 49297
	return (seed % 233280) / 233280
end

-- The first puff after `now` (server time, seconds).
function PuffTimes.next(userId: number, now: number): number
	local window = math.floor(now / PuffTimes.WINDOW)
	while true do
		local span = PuffTimes.WINDOW - 2 * PuffTimes.EDGE
		local at = window * PuffTimes.WINDOW + PuffTimes.EDGE + roll(userId, window) * span
		if at > now then
			return at
		end
		window += 1
	end
end

return table.freeze(PuffTimes)
