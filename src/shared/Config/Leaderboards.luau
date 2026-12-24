--!strict
-- Leaderboards that scroll along the bottom of the menu screen. Each one ranks a number kept in the
-- player's profile, stored in its own OrderedDataStore (written by LeaderboardService).

export type Board = {
	id: string,
	tickerLabel: string, -- its label in the strip
	art: string, -- icon beside the label (UI/Core/Icons)
	shown: number, -- how many players the strip names
	field: string, -- ProfileSchema field it ranks
	store: string, -- OrderedDataStore name
	unit: string, -- "chips", "hours" or "rooms"
}

local list: { Board } = {
	table.freeze({
		id = "Chips",
		tickerLabel = "TOP CHIPS",
		art = "chip",
		shown = 10,
		field = "chipsEarned",
		store = "HR_Top_ChipsEarned_v1",
		unit = "chips",
	}),
	table.freeze({
		id = "Hosts",
		tickerLabel = "TOP HOSTS",
		art = "crown",
		shown = 3,
		field = "roomsCreated",
		store = "HR_Top_RoomsCreated_v1",
		unit = "rooms",
	}),
	table.freeze({
		id = "Hours",
		tickerLabel = "MOST TIME IN THE CLUB",
		art = "star",
		shown = 3,
		field = "playSeconds",
		store = "HR_Top_PlaySeconds_v1",
		unit = "hours",
	}),
}

local Leaderboards = {}

Leaderboards.list = table.freeze(list)
Leaderboards.SIZE = 10 -- entries per board

-- "1,234,567", "12 rooms", "1 room", "3.5 h", "40 h", "< 1 h"
function Leaderboards.format(board: Board, value: number): string
	if board.unit == "chips" then
		local text = string.reverse((string.gsub(string.reverse(tostring(value)), "(%d%d%d)", "%1,")))
		return (string.gsub(text, "^,", ""))
	elseif board.unit == "rooms" then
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
