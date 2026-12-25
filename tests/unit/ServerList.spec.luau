local H = require("./Harness")
local ServerList = require("../../src/shared/Room/ServerList")

local NOW = 1_800_000_000

local function server(changes: { [string]: any }?): any
	local result: { [string]: any } = {
		name = "Late Night Table",
		hostName = "warmhost",
		hostDisplayName = "Nay",
		environmentId = "Yacht",
		game = "",
		language = "en",
		createdAt = NOW - 60,
	}
	for key, value in changes or {} do
		result[key] = value
	end
	return result
end

return function()
	H.suite("ServerList", function()
		H.test("flags come from two-letter country codes only", function()
			H.equal(ServerList.flag("DE"), "🇩🇪", "Germany")
			H.equal(ServerList.flag("US"), "🇺🇸", "United States")
			for _, bad in { "", "D", "de", "DEU", "??" } do
				H.equal(ServerList.flag(bad), nil, `"{bad}"`)
			end
		end)

		H.test("countries are counted, most players first, unknown ones left out", function()
			local tally = ServerList.tally({ "GB", "DE", "", "US", "DE" })
			H.equal(#tally, 3, "countries")
			H.equal(tally[1].code, "DE", "first")
			H.equal(tally[1].count, 2, "count")
			H.equal(tally[2].code, "GB", "ties go by code")
		end)

		H.test("language comes from the locale", function()
			H.equal(ServerList.languageOf("pt-br"), "pt", "Portuguese")
			H.equal(ServerList.languageOf("EN-US"), "en", "upper case")
			H.equal(ServerList.languageOf("xx-yy"), "", "unknown")
			H.equal(ServerList.languageOf(""), "", "empty")
		end)

		H.test("a server is new for a while, and never without a start time", function()
			H.equal(ServerList.isNew(NOW, NOW), true, "just opened")
			H.equal(ServerList.isNew(NOW - ServerList.NEW_SECONDS, NOW), false, "too old")
			H.equal(ServerList.isNew(nil, NOW), false, "listed by an older version")
		end)

		H.test("search finds the server name, the username and the display name", function()
			local any = ServerList.ANY
			for _, query in { "", "late NIGHT", "warmh", "@WarmHost", "nay" } do
				H.equal(ServerList.matches(server(), query, any, any, NOW), true, query)
			end
			H.equal(ServerList.matches(server(), "zzz", any, any, NOW), false, "no match")
			H.equal(ServerList.matches(server(), "%a", any, any, NOW), false, "not a pattern")
		end)

		H.test("filters", function()
			local any = ServerList.ANY
			local function passes(changes, show: string, language: string?)
				return ServerList.matches(server(changes), "", show, language or any, NOW)
			end
			H.equal(passes(nil, ServerList.NEW), true, "new")
			H.equal(passes({ createdAt = NOW - 9999 }, ServerList.NEW), false, "not new")
			H.equal(passes(nil, ServerList.CHATTING), true, "chatting")
			H.equal(passes({ game = "Joker" }, ServerList.CHATTING), false, "playing")
			H.equal(passes({ game = "Joker" }, ServerList.GAME .. "Joker"), true, "that game")
			H.equal(passes({ game = "Joker" }, ServerList.GAME .. "Meltdown"), false, "another game")
			H.equal(passes(nil, ServerList.MAP .. "Yacht"), true, "that room")
			H.equal(passes(nil, ServerList.MAP .. "SkyJet"), false, "another room")
			H.equal(passes(nil, any, "en"), true, "that language")
			H.equal(passes(nil, any, "de"), false, "another language")
		end)
	end)
end
