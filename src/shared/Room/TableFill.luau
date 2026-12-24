--!strict
-- How many bots (AI players) may join a table game, and where they sit. Pure rules, used
-- by the game picker to show the choice and by the server to check it again at the start.
--
-- People always come first: bots only get the seats nobody is sitting in, so with 3
-- people at a table of 9 there can be at most 6.

local TableFill = {}

export type Limits = {
	seats: number, -- at the table
	min: number, -- fewest players the game works with
	max: number, -- most players it takes
}

-- The fewest bots the game needs and the most that fit, with `people` at the table.
function TableFill.range(people: number, limits: Limits): (number, number)
	local most = math.max(0, math.min(limits.seats, limits.max) - people)
	return math.clamp(limits.min - people, 0, most), most
end

-- The bots that really play when `wanted` were asked for (someone may have sat down since).
function TableFill.bots(people: number, wanted: number, limits: Limits): number
	local _, most = TableFill.range(people, limits)
	return math.clamp(math.floor(wanted), 0, most)
end

-- Why the game can't start like this, or nil when it can.
function TableFill.problem(name: string, people: number, wanted: number, limits: Limits): string?
	if people < 1 then
		return "Someone needs to sit at the table first."
	end
	local short = limits.min - people - TableFill.bots(people, wanted, limits)
	if short <= 0 then
		return nil
	end
	local bots = if short == 1 then "1 more bot" else `{short} more bots`
	return `{name} needs at least {limits.min} players. Add {bots} or wait for more people.`
end

-- Picks `count` of the `free` seats (in order), spread round the table. The host's seat is
-- only used when every other one is taken.
function TableFill.seats(free: { number }, count: number, hostSeat: number): { number }
	local others = {}
	for _, seat in free do
		if seat ~= hostSeat then
			table.insert(others, seat)
		end
	end
	local picks = {}
	local spread = math.min(count, #others)
	for i = 1, spread do
		picks[i] = others[math.floor((i - 0.5) * #others / spread) + 1]
	end
	if count > spread and table.find(free, hostSeat) then
		table.insert(picks, hostSeat)
	end
	return picks
end

return TableFill
