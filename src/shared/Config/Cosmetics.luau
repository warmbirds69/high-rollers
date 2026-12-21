--!strict
-- Social identity cosmetics (Milestone 8): speaking borders, profile frames and titles.
-- Every item is earned from real profile stats; nothing here is bought (Robux and
-- Credits items come with the Shop). The server checks unlocks before equipping.
--
--   border  the halo around your picture while you talk (seat row, players panel, cards)
--   frame   the ring around your picture on your profile card and the players panel
--   title   a line under your name on your profile card and the players panel

export type Kind = string -- "border" | "frame" | "title"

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
	colors: { string }, -- hex; one colour, or two for a gradient (borders and frames)
	unlock: Unlock?, -- nil = everyone has it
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

	-- Profile frames
	{ id = "frame_plain", kind = "frame", name = "Plain", colors = { "#3A3642" } },
	{
		id = "frame_gilded",
		kind = "frame",
		name = "Gilded",
		colors = { GOLD },
		unlock = { stat = "visits", min = 3 },
	},
	{
		id = "frame_velvet",
		kind = "frame",
		name = "Velvet",
		colors = { PURPLE },
		unlock = { stat = "playSeconds", min = 10 * HOUR },
	},
	{
		id = "frame_champagne",
		kind = "frame",
		name = "Champagne",
		colors = { GOLD_SOFT, IVORY },
		unlock = { stat = "roomsVisited", min = 25 },
	},
	{
		id = "frame_highroller",
		kind = "frame",
		name = "High Roller",
		colors = { GOLD, PURPLE },
		unlock = { stat = "roomsCreated", min = 10 },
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
}

local Cosmetics = {}

Cosmetics.KINDS = table.freeze({ "border", "frame", "title" } :: { Kind })

-- Equipped by default (and when a saved id no longer exists).
Cosmetics.DEFAULT = table.freeze({
	border = "border_classic",
	frame = "frame_plain",
	title = "title_none",
} :: { [string]: string })

-- Player attribute that carries each equipped id to every client.
Cosmetics.ATTRIBUTE = table.freeze({
	border = "HR_Border",
	frame = "HR_Frame",
	title = "HR_Title",
} :: { [string]: string })

local byId: { [string]: Item } = {}
local byKind: { [string]: { Item } } = { border = {}, frame = {}, title = {} }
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

function Cosmetics.isUnlocked(item: Item, stats: Stats): boolean
	local have, need = Cosmetics.progress(item, stats)
	return have >= need
end

-- "Host 3 rooms", "Spend 5 hours in the club", "Everyone has this"
function Cosmetics.requirement(item: Item): string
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

return table.freeze(Cosmetics)
