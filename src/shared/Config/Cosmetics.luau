--!strict
-- Social identity cosmetics (Milestone 8): speaking borders and titles.
-- Most are earned from real profile stats; the rest are bought once with Credits in the
-- Credits shop (`credits`) and kept for good. Never with Robux, never at random. The server
-- checks unlocks before equipping.
--
--   border  the halo around your picture while you talk (seat row, players panel, cards)
--   title   a line under your name on your profile card and the players panel

export type Kind = string -- "border" | "title"

-- Profile numbers an unlock can use. Same names as ProfileSchema.Summary.
export type Stats = {
	memberSince: number,
	playSeconds: number,
	visits: number,
	roomsCreated: number,
	roomsVisited: number,
}

export type Unlock = { stat: string, min: number } | { joinedBefore: number }

export type Item = {
	id: string,
	kind: Kind,
	name: string,
	colors: { string }, -- hex; one colour, or more for a gradient
	unlock: Unlock?, -- nil = everyone has it (unless it has a Credits price)
	credits: number?, -- price in the Credits shop
	tier: string?, -- of Credits items: "Common" | "Rare" | "Exclusive" | "Legendary"
}

-- Hex strings, so this file also loads in unit tests (Color3.fromHex on the client).
local GREEN = "#3DD68C"
local GOLD = "#D4AF37"
local GOLD_SOFT = "#F1D27A"
local PURPLE = "#7B4FE0"
local PURPLE_SOFT = "#B08CFF"
local IVORY = "#F0EADC"
local ROSE = "#E87896"

local HOUR = 3600
-- Founding Member: everyone whose first visit is before this date (1 March 2027, UTC).
local FOUNDING_CUTOFF = 1803859200

local items: { Item } = {
	-- Speaking borders
	{ id = "border_classic", kind = "border", name = "Classic Green", colors = { GREEN } },
	{
		id = "border_gold",
		kind = "border",
		name = "Gold Leaf",
		colors = { GOLD },
		unlock = { stat = "roomsCreated", min = 3 },
	},
	{
		id = "border_violet",
		kind = "border",
		name = "Velvet Violet",
		colors = { PURPLE_SOFT },
		unlock = { stat = "visits", min = 5 },
	},
	{
		id = "border_ivory",
		kind = "border",
		name = "Ivory",
		colors = { IVORY },
		unlock = { stat = "playSeconds", min = 5 * HOUR },
	},
	{
		id = "border_rose",
		kind = "border",
		name = "Rose",
		colors = { ROSE },
		unlock = { stat = "roomsVisited", min = 15 },
	},
	{
		id = "border_royal",
		kind = "border",
		name = "Royal",
		colors = { GOLD, PURPLE },
		unlock = { stat = "roomsCreated", min = 15 },
	},

	-- Speaking borders in the Credits shop. A day's vault, room visit and a few games pay
	-- about 400 Credits (Economy/EconomyRules).
	{
		id = "border_ice",
		kind = "border",
		name = "Ice Blue",
		colors = { "#7FD4FF" },
		tier = "Common",
		credits = 250,
	},
	{
		id = "border_ember",
		kind = "border",
		name = "Ember",
		colors = { "#FF6A3D", "#FFD23D" },
		tier = "Rare",
		credits = 600,
	},
	{
		id = "border_neon",
		kind = "border",
		name = "Neon Lights",
		colors = { "#FF4FD8", "#4FE3FF" },
		tier = "Exclusive",
		credits = 1500,
	},
	{
		id = "border_prism",
		kind = "border",
		name = "Prism",
		colors = { "#FF5F6D", "#FFC371", "#3DD68C", "#4FA8FF", "#B08CFF" },
		tier = "Legendary",
		credits = 4000,
	},

	-- Titles (the name is the title text)
	{ id = "title_none", kind = "title", name = "No title", colors = {} },
	{
		id = "title_founding",
		kind = "title",
		name = "Founding Member",
		colors = { GOLD },
		unlock = { joinedBefore = FOUNDING_CUTOFF },
	},
	{
		id = "title_host",
		kind = "title",
		name = "The Host",
		colors = { GOLD_SOFT },
		unlock = { stat = "roomsCreated", min = 5 },
	},
	{
		id = "title_face",
		kind = "title",
		name = "Familiar Face",
		colors = { IVORY },
		unlock = { stat = "visits", min = 10 },
	},
	{
		id = "title_socialite",
		kind = "title",
		name = "Socialite",
		colors = { PURPLE_SOFT },
		unlock = { stat = "roomsVisited", min = 20 },
	},
	{
		id = "title_nightowl",
		kind = "title",
		name = "Night Owl",
		colors = { PURPLE_SOFT },
		unlock = { stat = "playSeconds", min = 25 * HOUR },
	},
	{
		id = "title_smooth",
		kind = "title",
		name = "Smooth Talker",
		colors = { "#7FD4FF" },
		tier = "Common",
		credits = 250,
	},
	{
		id = "title_trouble",
		kind = "title",
		name = "Trouble",
		colors = { "#FF6A3D", "#FFD23D" },
		tier = "Rare",
		credits = 600,
	},
	{
		id = "title_party",
		kind = "title",
		name = "Life of the Party",
		colors = { "#FF4FD8", "#4FE3FF" },
		tier = "Exclusive",
		credits = 1500,
	},
	{
		id = "title_mainevent",
		kind = "title",
		name = "The Main Event",
		colors = { GOLD_SOFT, "#FFFFFF", GOLD },
		tier = "Legendary",
		credits = 4000,
	},
}

local Cosmetics = {}

Cosmetics.KINDS = table.freeze({ "border", "title" } :: { Kind })

-- Equipped by default (and when a saved id no longer exists).
Cosmetics.DEFAULT = table.freeze({
	border = "border_classic",
	title = "title_none",
} :: { [string]: string })

-- Player attribute that carries each equipped id to every client.
Cosmetics.ATTRIBUTE = table.freeze({
	border = "HR_Border",
	title = "HR_Title",
} :: { [string]: string })

-- Items the Credits shop no longer has, with the price they were sold for. Profile frames
-- were taken out of the game; whoever bought one gets those Credits back. Keep this list for
-- good: a player may come back a year from now.
Cosmetics.REFUNDED = table.freeze({
	frame_silver = 250,
	frame_rosegold = 600,
	frame_midnight = 1500,
	frame_diamond = 4000,
} :: { [string]: number })

local byId: { [string]: Item } = {}
local byKind: { [string]: { Item } } = { border = {}, title = {} }
for _, item in items do
	byId[item.id] = item
	table.insert(byKind[item.kind], item)
end

function Cosmetics.get(id: any): Item?
	return if type(id) == "string" then byId[id] else nil
end

function Cosmetics.list(kind: Kind): { Item }
	return byKind[kind] or {}
end

-- The Credits shop's items of a kind, cheapest first.
function Cosmetics.forCredits(kind: Kind): { Item }
	local result = {}
	for _, item in Cosmetics.list(kind) do
		if item.credits then
			table.insert(result, item)
		end
	end
	return result
end

-- The item to show for an id of a kind: the default when the id is unknown.
function Cosmetics.resolve(kind: Kind, id: any): Item
	local item = Cosmetics.get(id)
	if item and item.kind == kind then
		return item
	end
	return byId[Cosmetics.DEFAULT[kind]]
end

-- Progress towards an item: current value, target value (both 1/1 for default items).
function Cosmetics.progress(item: Item, stats: Stats): (number, number)
	local unlock = item.unlock :: any
	if unlock == nil then
		return 1, 1
	end
	if unlock.joinedBefore then
		return if stats.memberSince < unlock.joinedBefore then 1 else 0, 1
	end
	local value = (stats :: any)[unlock.stat]
	return if type(value) == "number" then math.min(value, unlock.min) else 0, unlock.min
end

-- bought: ids the player bought with Credits (profile.clubItems).
function Cosmetics.isUnlocked(item: Item, stats: Stats, bought: { string }): boolean
	if item.credits then
		return table.find(bought, item.id) ~= nil
	end
	local have, need = Cosmetics.progress(item, stats)
	return have >= need
end

-- "Host 3 rooms", "Spend 5 hours in the club", "Everyone has this"
function Cosmetics.requirement(item: Item): string
	if item.credits then
		return "Sold in the Credits shop"
	end
	local unlock = item.unlock :: any
	if unlock == nil then
		return "Everyone has this"
	end
	if unlock.joinedBefore then
		return "First visit before 1 March 2027"
	end
	local n = unlock.min
	if unlock.stat == "roomsCreated" then
		return if n == 1 then "Host 1 room" else `Host {n} rooms`
	elseif unlock.stat == "roomsVisited" then
		return `Join {n} rooms`
	elseif unlock.stat == "visits" then
		return `Visit HIGH ROLLERS {n} times`
	elseif unlock.stat == "playSeconds" then
		return `Spend {math.floor(n / HOUR)} hours in the club`
	end
	return "Locked"
end

-- "3/5", "2.5/10 h"
function Cosmetics.progressText(item: Item, stats: Stats): string
	local unlock = item.unlock :: any
	if unlock == nil or unlock.joinedBefore then
		return ""
	end
	local have, need = Cosmetics.progress(item, stats)
	if unlock.stat == "playSeconds" then
		return `{math.floor(have / HOUR * 10) / 10}/{math.floor(need / HOUR)} h`
	end
	return `{have}/{need}`
end

-- Player attribute with the ids bought with Credits (comma-separated).
Cosmetics.BOUGHT_ATTRIBUTE = "HR_ClubItems"

-- Takes REFUNDED items out of the ids a player bought, in place, and returns the Credits to
-- give back for them. Taking them out is what makes it pay only once.
function Cosmetics.takeRefunded(bought: { string }): number
	local total = 0
	for i = #bought, 1, -1 do
		local price = Cosmetics.REFUNDED[bought[i]]
		if price then
			table.remove(bought, i)
			total += price
		end
	end
	return total
end

export type Refusal = "Unknown" | "Owned" | "TooPoor"

-- Whether an item can be bought with this many Credits.
function Cosmetics.checkBuy(item: Item?, credits: number, bought: { string }): (boolean, Refusal?, number?)
	if not item or not item.credits then
		return false, "Unknown", nil
	end
	if table.find(bought, item.id) then
		return false, "Owned", item.credits
	end
	if credits < item.credits then
		return false, "TooPoor", item.credits
	end
	return true, nil, item.credits
end

return table.freeze(Cosmetics)
