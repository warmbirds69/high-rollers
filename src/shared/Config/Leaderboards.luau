--!strict
-- Leaderboards shown on the Lounge LED wall. Each one ranks a number kept in the
-- player's profile, stored in its own OrderedDataStore (written by LeaderboardService).

export type Board = {
	id: string,
	title: string, -- shown above the list
	tickerLabel: string, -- short label in the scrolling ticker
	field: string, -- ProfileSchema field it ranks
	store: string, -- OrderedDataStore name
	unit: string, -- "hours" or "rooms"
}

local list: { Board } = {
	table.freeze({
		id = "Hosts",
		title = "Top hosts",
		tickerLabel = "TOP HOST",
		field = "roomsCreated",
		store = "HR_Top_RoomsCreated_v1",
		unit = "rooms",
	}),
	table.freeze({
		id = "Hours",
		title = "Most time in the club",
		tickerLabel = "MOST TIME IN THE CLUB",
		field = "playSeconds",
		store = "HR_Top_PlaySeconds_v1",
		unit = "hours",
	}),
}

local Leaderboards = {}

Leaderboards.list = table.freeze(list)
Leaderboards.SIZE = 10 -- entries per board

-- "12 rooms", "1 room", "3.5 h", "40 h", "< 1 h"
function Leaderboards.format(board: Board, value: number): string
	if board.unit == "rooms" then
		return if value == 1 then "1 room" else `{value} rooms`
	end
	local hours = value / 3600
	if hours < 1 then
		return "< 1 h"
	elseif hours < 10 then
		return `{math.floor(hours * 10) / 10} h`
	end
	return `{math.floor(hours)} h`
end

return table.freeze(Leaderboards)
