--!strict
-- The rules of the server list, kept free of Roblox types so they can be unit-tested:
-- which servers are new, what language and countries to show, and what a filter lets through.

local ServerList = {}

ServerList.NEW_SECONDS = 15 * 60 -- a server wears the NEW badge this long after it opens
ServerList.GUESTS_SHOWN = 5 -- faces on a card besides the host's
ServerList.COUNTRIES_SHOWN = 4 -- flags on a card; the rest become "+N"

ServerList.ANY = "any" -- either filter: let everything through
ServerList.NEW = "new"
ServerList.CHATTING = "chatting"
-- Filters for one game or one room are these plus its id.
ServerList.GAME = "game:"
ServerList.MAP = "map:"

export type Country = { code: string, count: number }

-- The part of a listed server that the filters read.
export type Filterable = {
	name: string,
	hostName: string,
	hostDisplayName: string?,
	environmentId: string,
	game: string?, -- id of the running game, "" when the table is free
	language: string?,
	createdAt: number?,
}

export type Language = { code: string, name: string, flag: string }

local INDICATOR_A = 0x1F1E6 -- the regional indicator letter A; two of them make a flag

-- "DE" -> the German flag. nil for anything that isn't a two-letter country code.
function ServerList.flag(code: string): string?
	if not string.match(code, "^%u%u$") then
		return nil
	end
	local first, second = string.byte(code, 1, 2)
	return utf8.char(INDICATOR_A + first - 65, INDICATOR_A + second - 65)
end

local LANGUAGES: { Language } = {}
for _, entry in
	{
		{ "en", "English", "US" },
		{ "es", "Spanish", "ES" },
		{ "pt", "Portuguese", "BR" },
		{ "fr", "French", "FR" },
		{ "de", "German", "DE" },
		{ "it", "Italian", "IT" },
		{ "pl", "Polish", "PL" },
		{ "ru", "Russian", "RU" },
		{ "tr", "Turkish", "TR" },
		{ "ar", "Arabic", "SA" },
		{ "id", "Indonesian", "ID" },
		{ "vi", "Vietnamese", "VN" },
		{ "th", "Thai", "TH" },
		{ "ja", "Japanese", "JP" },
		{ "ko", "Korean", "KR" },
		{ "zh", "Chinese", "CN" },
	}
do
	table.insert(LANGUAGES, { code = entry[1], name = entry[2], flag = ServerList.flag(entry[3]) :: string })
end
ServerList.languages = LANGUAGES

-- "pt-br" -> "pt". "" for a language the list doesn't know.
function ServerList.languageOf(localeId: string): string
	local base = string.lower(string.match(localeId, "^%a+") or "")
	for _, language in LANGUAGES do
		if language.code == base then
			return base
		end
	end
	return ""
end

function ServerList.language(code: string?): Language?
	for _, language in LANGUAGES do
		if language.code == code then
			return language
		end
	end
	return nil
end

-- How many players are from each country, most first. Only totals ever leave the room's
-- server, never which player is from where.
function ServerList.tally(codes: { string }): { Country }
	local counts: { [string]: number } = {}
	for _, code in codes do
		if ServerList.flag(code) then
			counts[code] = (counts[code] or 0) + 1
		end
	end
	local result: { Country } = {}
	for code, count in counts do
		table.insert(result, { code = code, count = count })
	end
	table.sort(result, function(a, b)
		if a.count ~= b.count then
			return a.count > b.count
		end
		return a.code < b.code
	end)
	return result
end

function ServerList.isNew(createdAt: number?, now: number): boolean
	return createdAt ~= nil and now - createdAt < ServerList.NEW_SECONDS
end

local function contains(text: string?, query: string): boolean
	return text ~= nil and string.find(string.lower(text), query, 1, true) ~= nil
end

-- Whether a server passes the search text and both filters.
function ServerList.matches(
	server: Filterable,
	query: string,
	show: string,
	language: string,
	now: number
): boolean
	query = string.gsub(string.lower(query), "^@", "") -- people type "@name" for a host
	if
		query ~= ""
		and not (
			contains(server.name, query)
			or contains(server.hostName, query)
			or contains(server.hostDisplayName, query)
		)
	then
		return false
	end
	if language ~= ServerList.ANY and server.language ~= language then
		return false
	end
	local running = server.game or ""
	if show == ServerList.ANY then
		return true
	elseif show == ServerList.NEW then
		return ServerList.isNew(server.createdAt, now)
	elseif show == ServerList.CHATTING then
		return running == ""
	end
	return show == ServerList.GAME .. running or show == ServerList.MAP .. server.environmentId
end

return ServerList
