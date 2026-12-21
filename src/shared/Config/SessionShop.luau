--!strict
-- The chip shop in every room (Milestone 9). Prices are in Table Chips.
--   session  lasts until you leave the room server
--   timed    lasts `seconds`, then can be bought again
--   uses     a pack of `uses` plays (reactions, the Toast), fired from the left rail;
--            `cooldown` seconds between plays. Unused plays reset when you leave.
-- keepsakePrice: the item can also be bought as a Keepsake, saved to your profile and
-- shown in every server (nil = session only). Everything is cosmetic; nothing is random.
-- unique: one per room server (Legendary); while someone owns it nobody else can buy it.
-- needs: a worn category the player must have first (the Toast needs a drink).
-- Drinks are mocktails.
-- Colours are hex strings so this file loads in unit tests.

export type Category = string -- "seat" | "drink" | "nameplate" | "aura" | "entrance" | "reaction"
export type Kind = string -- "session" | "timed" | "uses"

export type Item = {
	id: string,
	category: Category,
	name: string,
	description: string,
	tier: string, -- "Common" | "Rare" | "Exclusive" | "Legendary"
	price: number,
	kind: Kind,
	seconds: number?,
	cooldown: number?,
	uses: number?,
	icon: string?, -- rail icon for "uses" items
	keepsakePrice: number?,
	unique: boolean?,
	needs: string?,
	colors: { string },
}

local GOLD = "#D4AF37"
local GOLD_SOFT = "#F1D27A"
local PURPLE = "#7B4FE0"
local PURPLE_SOFT = "#B08CFF"

local items: { Item } = {
	-- Seats: your chair (table or audience) becomes something grander.
	{
		id = "seat_velvet",
		category = "seat",
		name = "Velvet Chair",
		description = "A deep purple velvet chair with gold studs.",
		tier = "Common",
		price = 300,
		kind = "session",
		keepsakePrice = 1500,
		colors = { "#5A2E9A", GOLD },
	},
	{
		id = "seat_vip",
		category = "seat",
		name = "VIP Lounge Seat",
		description = "A wide black leather wingback with a glowing gold edge.",
		tier = "Rare",
		price = 1500,
		kind = "session",
		keepsakePrice = 7500,
		colors = { "#18161C", GOLD },
	},
	{
		id = "seat_goldthrone",
		category = "seat",
		name = "Gold Throne",
		description = "A tall gold throne with a purple cushion.",
		tier = "Exclusive",
		price = 5000,
		kind = "session",
		keepsakePrice = 25000,
		colors = { GOLD, PURPLE },
	},
	{
		id = "seat_royal",
		category = "seat",
		name = "Royal Throne",
		description = "A towering throne with a crown crest and its own spotlight. Only one per room.",
		tier = "Legendary",
		price = 12000,
		kind = "session",
		unique = true,
		colors = { GOLD_SOFT, PURPLE },
	},

	-- Drinks: huge, held in your hand for 10 minutes; press Drink on the left to gulp.
	{
		id = "drink_soda",
		category = "drink",
		name = "Draft Soda Pitcher",
		description = "A giant pitcher of draft soda with a foamy head. Gulp it down for 10 minutes.",
		tier = "Rare",
		price = 250,
		kind = "timed",
		seconds = 600,
		colors = { "#6B3A1E", "#F4E6C8" },
	},
	{
		id = "drink_grape",
		category = "drink",
		name = "Sparkling Grape Juice",
		description = "A huge bottle of fizzing sparkling grape juice. Lasts 10 minutes.",
		tier = "Exclusive",
		price = 600,
		kind = "timed",
		seconds = 600,
		colors = { "#7B2FBF", GOLD },
	},
	{
		id = "drink_toast",
		category = "drink",
		name = "Toast",
		description = "5 toasts: raise your drink to the room, with a clink. Needs a drink in your hand.",
		tier = "Common",
		price = 150,
		kind = "uses",
		uses = 5,
		icon = "bell",
		cooldown = 8,
		needs = "drink",
		colors = { GOLD },
	},

	-- Flair: nameplates, auras and entrances.
	{
		id = "nameplate_gold",
		category = "nameplate",
		name = "Gold Nameplate",
		description = "A glowing gold name tag above your head.",
		tier = "Common",
		price = 300,
		kind = "session",
		keepsakePrice = 1500,
		colors = { GOLD },
	},
	{
		id = "nameplate_neon",
		category = "nameplate",
		name = "Neon Nameplate",
		description = "A purple neon name tag that pulses.",
		tier = "Rare",
		price = 1000,
		kind = "session",
		keepsakePrice = 5000,
		colors = { PURPLE_SOFT },
	},
	{
		id = "nameplate_shimmer",
		category = "nameplate",
		name = "Shimmer Nameplate",
		description = "A name tag with a moving gold-to-purple shimmer.",
		tier = "Exclusive",
		price = 4000,
		kind = "session",
		keepsakePrice = 20000,
		colors = { GOLD, PURPLE },
	},
	{
		id = "aura_golddust",
		category = "aura",
		name = "Gold Dust Aura",
		description = "Gold dust drifts around you.",
		tier = "Rare",
		price = 1500,
		kind = "session",
		keepsakePrice = 7500,
		colors = { GOLD_SOFT },
	},
	{
		id = "aura_starfield",
		category = "aura",
		name = "Starfield Aura",
		description = "Tiny stars twinkle all around you.",
		tier = "Exclusive",
		price = 6000,
		kind = "session",
		keepsakePrice = 30000,
		colors = { "#FFFFFF", GOLD_SOFT },
	},
	{
		id = "entrance_spotlight",
		category = "entrance",
		name = "Spotlight Entrance",
		description = "Each time you take a table seat: a spotlight, a gold burst and a chime.",
		tier = "Rare",
		price = 2500,
		kind = "session",
		keepsakePrice = 12500,
		colors = { GOLD_SOFT },
	},
	{
		id = "entrance_redcarpet",
		category = "entrance",
		name = "Red Carpet Entrance",
		description = "A red carpet rolls out to your table seat and a camera flash goes off.",
		tier = "Exclusive",
		price = 8000,
		kind = "session",
		keepsakePrice = 40000,
		colors = { "#B3202E", GOLD },
	},

	-- Emotes: packs of 5 plays everyone sees, fired from the left rail.
	{
		id = "reaction_confetti",
		category = "reaction",
		name = "Confetti",
		description = "5 bursts of confetti above you.",
		tier = "Common",
		price = 150,
		kind = "uses",
		uses = 5,
		icon = "star",
		cooldown = 5,
		colors = { GOLD, PURPLE_SOFT, "#FFFFFF" },
	},
	{
		id = "reaction_applause",
		category = "reaction",
		name = "Applause",
		description = "5 rounds of clapping hands and gold sparks.",
		tier = "Common",
		price = 150,
		kind = "uses",
		uses = 5,
		icon = "hand",
		cooldown = 5,
		colors = { GOLD_SOFT },
	},
	{
		id = "reaction_hearts",
		category = "reaction",
		name = "Hearts",
		description = "5 bunches of hearts floating up above you.",
		tier = "Common",
		price = 150,
		kind = "uses",
		uses = 5,
		icon = "smile",
		cooldown = 5,
		colors = { "#E87896" },
	},
	{
		id = "reaction_sick",
		category = "reaction",
		name = "Throw Up",
		description = "5 times feeling sick: a green face and a splash. Use when someone says something gross.",
		tier = "Common",
		price = 150,
		kind = "uses",
		uses = 5,
		icon = "triangle-alert",
		cooldown = 5,
		colors = { "#7CC242" },
	},
}

local SessionShop = {}

-- Categories in shop order, with the tab label and whether one item is worn at a time.
SessionShop.CATEGORIES = table.freeze({
	{ id = "seat", label = "Seats", worn = true },
	{ id = "drink", label = "Drinks", worn = true },
	{ id = "nameplate", label = "Nameplates", worn = true },
	{ id = "aura", label = "Auras", worn = true },
	{ id = "entrance", label = "Entrances", worn = true },
	{ id = "reaction", label = "Emotes", worn = false },
})

-- Shop tabs, each showing one or more categories in order.
SessionShop.TABS = table.freeze({
	{ id = "seats", label = "Seats", categories = { "seat" } },
	{ id = "drinks", label = "Drinks", categories = { "drink" } },
	{ id = "flair", label = "Flair", categories = { "nameplate", "aura", "entrance" } },
	{ id = "emotes", label = "Emotes", categories = { "reaction" } },
})

-- Player attribute holding the worn item of each worn category ("" = none).
SessionShop.ATTRIBUTE = table.freeze({
	seat = "HR_SeatStyle",
	drink = "HR_Drink",
	nameplate = "HR_Nameplate",
	aura = "HR_Aura",
	entrance = "HR_Entrance",
} :: { [string]: string })

-- Player attribute with the server time (workspace:GetServerTimeNow) a drink runs out.
SessionShop.DRINK_UNTIL = "HR_DrinkUntil"

local byId: { [string]: Item } = {}
for _, item in items do
	byId[item.id] = item
end

SessionShop.items = table.freeze(items)

function SessionShop.get(id: any): Item?
	return if type(id) == "string" then byId[id] else nil
end

function SessionShop.inCategory(category: string): { Item }
	local result = {}
	for _, item in items do
		if item.category == category then
			table.insert(result, item)
		end
	end
	return result
end

function SessionShop.isWorn(category: string): boolean
	return SessionShop.ATTRIBUTE[category] ~= nil
end

export type Refusal = "Unknown" | "NotKeepsake" | "Owned" | "TooPoor" | "Cooldown" | "Taken" | "Needs" | "NoUses"

-- What the room knows about a purchase: `taken` = another player owns this unique item;
-- `hasNeed` = the player has the item's `needs` category (for example a drink).
export type RoomState = { taken: boolean?, hasNeed: boolean? }

-- Whether a purchase may go ahead. owned: session (or active timed) or keepsake
-- ownership of the item; lastUsed: os.clock() of the last one-off use (nil = never).
function SessionShop.check(
	item: Item?,
	asKeepsake: boolean,
	balance: number,
	ownedSession: boolean,
	ownedKeepsake: boolean,
	_lastUsed: number?, -- unused since reactions became packs (plays are checked by checkUse)
	_now: number,
	room: RoomState?
): (boolean, Refusal?, number?)
	if not item then
		return false, "Unknown", nil
	end
	if item.unique and room and room.taken then
		return false, "Taken", nil
	end

	if asKeepsake then
		if not item.keepsakePrice then
			return false, "NotKeepsake", nil
		end
		-- One purchase per item: bought for this session or kept, it can't be bought again.
		if ownedKeepsake or ownedSession then
			return false, "Owned", nil
		end
		local price = item.keepsakePrice :: number
		if balance < price then
			return false, "TooPoor", price
		end
		return true, nil, price
	end
	-- Session items once per visit; a timed item (drink) again only after it runs out.
	-- Packs of plays ("uses") can be bought again any time.
	if item.kind ~= "uses" and (ownedSession or ownedKeepsake) then
		return false, "Owned", nil
	end
	if balance < item.price then
		return false, "TooPoor", item.price
	end
	return true, nil, item.price
end

-- Whether a "uses" item can be played now: plays left, the cooldown, and its `needs`.
function SessionShop.checkUse(
	item: Item?,
	left: number,
	lastUsed: number?,
	now: number,
	room: RoomState?
): (boolean, Refusal?)
	if not item or item.kind ~= "uses" then
		return false, "Unknown"
	end
	if left <= 0 then
		return false, "NoUses"
	end
	if lastUsed and now - lastUsed < (item.cooldown or 0) then
		return false, "Cooldown"
	end
	if item.needs and not (room and room.hasNeed) then
		return false, "Needs"
	end
	return true, nil
end

-- "reaction_confetti=3,drink_toast=5" <-> { reaction_confetti = 3, drink_toast = 5 }
function SessionShop.encodeUses(uses: { [string]: number }): string
	local parts = {}
	for id, count in uses do
		if count > 0 then
			table.insert(parts, `{id}={count}`)
		end
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

function SessionShop.decodeUses(text: any): { [string]: number }
	local result: { [string]: number } = {}
	if type(text) == "string" then
		for id, count in string.gmatch(text, "([%w_]+)=(%d+)") do
			result[id] = tonumber(count) :: number
		end
	end
	return result
end

-- Player attribute with the plays left of every "uses" item.
SessionShop.USES_ATTRIBUTE = "HR_ShopUses"

SessionShop.REFUSAL_TEXT = table.freeze({
	Unknown = "That item isn't in the shop.",
	NotKeepsake = "That item can't be kept.",
	Owned = "You already own that.",
	TooPoor = "You don't have enough chips yet.",
	Cooldown = "Give it a few seconds.",
	Taken = "Someone in this room already has that. Only one per room.",
	Needs = "You need a drink in your hand first.",
	NoUses = "You're out of those. Get more in the Chip shop.",
} :: { [string]: string })

return table.freeze(SessionShop)
