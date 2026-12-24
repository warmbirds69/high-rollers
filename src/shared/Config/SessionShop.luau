--!strict
-- The chip shop in every room (Milestone 9). Prices are in Table Chips.
--   session  lasts until you leave the room server
--   sips     a drink with `sips` gulps in it; it's gone when you finish it, then can be
--            bought again
--   uses     a pack of `uses` plays (emotes), fired from the left rail;
--            `cooldown` seconds between plays. Unused plays reset when you leave.
-- keepsakePrice: the item can also be bought as a Keepsake, saved to your profile and
-- shown in every server (nil = session only). Everything is cosmetic; nothing is random.
-- unique: one per room server (Legendary); while someone owns it nobody else can buy it.
-- needs: a worn category the player must have first (for example "drink").
-- Drinks are soda and grape juice, in name, look and text: Roblox allows alcohol, and acting
-- drunk, only in 18+ experiences. So no beer, champagne or "shots" in here.
-- roundPrice: what a round of that drink costs. Everyone at the table gets one and drinks it
-- on the spot; drinks they already hold are untouched.
-- Colours are hex strings so this file loads in unit tests.

export type Category = string -- "seat" | "drink" | "nameplate" | "aura" | "entrance" | "reaction"
export type Kind = string -- "session" | "sips" | "uses"

export type Item = {
	id: string,
	category: Category,
	name: string,
	description: string,
	tier: string, -- "Common" | "Rare" | "Exclusive" | "Legendary"
	price: number,
	kind: Kind,
	sips: number?,
	roundPrice: number?,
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

	-- Drinks: huge, held in your hand; click an empty part of the screen to chug, press Q
	-- to toast (free while you hold one).
	{
		id = "drink_fizz",
		category = "drink",
		name = "Fizz Pop",
		description = "A little glass of clear sparkling soda. Down it in one.",
		tier = "Common",
		price = 40,
		kind = "sips",
		sips = 1,
		roundPrice = 150,
		colors = { "#DEEEFA", GOLD },
	},
	{
		id = "drink_soda",
		category = "drink",
		name = "Frosty Soda Mug",
		description = "A huge glass mug of ice-cold soda with a foamy head. 8 big chugs.",
		tier = "Rare",
		price = 250,
		kind = "sips",
		sips = 8,
		roundPrice = 500,
		colors = { "#6B3A1E", "#F4E6C8" },
	},
	{
		id = "drink_grape",
		category = "drink",
		name = "Sparkling Grape Juice",
		description = "A huge gold-topped bottle of sparkling grape juice. 16 big chugs.",
		tier = "Exclusive",
		price = 600,
		kind = "sips",
		sips = 16,
		roundPrice = 1200,
		colors = { "#7B2FBF", GOLD },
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
		id = "aura_fart",
		category = "aura",
		name = "Fart Aura",
		description = "Silent but green: a puff of smoke from your seat at random moments.",
		tier = "Common",
		price = 200,
		kind = "session",
		keepsakePrice = 1000,
		colors = { "#8CCB3C" },
	},
	{
		id = "aura_fire",
		category = "aura",
		name = "Fire Aura",
		description = "Flames burn round the back of your chair.",
		tier = "Rare",
		price = 600,
		kind = "session",
		keepsakePrice = 3000,
		colors = { "#FF8A2A", "#E23410" },
	},
	{
		id = "aura_galaxy",
		category = "aura",
		name = "Galaxy Aura",
		description = "Comets, planets and stars orbit your seat.",
		tier = "Exclusive",
		price = 1500,
		kind = "session",
		keepsakePrice = 7500,
		colors = { "#9660FF", "#5496FF" },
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
		id = "entrance_confetti",
		category = "entrance",
		name = "Confetti Entrance",
		description = "Two gold cannons fire confetti and ribbons as you take a table seat.",
		tier = "Rare",
		price = 600,
		kind = "session",
		keepsakePrice = 3000,
		colors = { GOLD, PURPLE_SOFT },
	},
	{
		id = "entrance_lightning",
		category = "entrance",
		name = "Lightning Strike Entrance",
		description = "A storm gathers and lightning strikes behind you as you take a table seat.",
		tier = "Exclusive",
		price = 1500,
		kind = "session",
		keepsakePrice = 7500,
		colors = { "#F0F4FF", "#8074FF" },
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

-- Items that were taken out of the shop, and what their owners have instead (2026-12-24).
SessionShop.REPLACED = table.freeze({
	aura_golddust = "aura_fire",
	aura_starfield = "aura_galaxy",
	entrance_redcarpet = "entrance_lightning",
} :: { [string]: string })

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

-- Player attribute with the chugs left in the drink in your hand.
SessionShop.SIPS_ATTRIBUTE = "HR_DrinkSips"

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

-- A round for the table, in seconds from the moment it is poured: the drinks land, everyone
-- slams them down, lifts them, has emptied them, puts them down, and it's over.
SessionShop.ROUND_TIMES = table.freeze({
	land = 0.6,
	slam = 1.45,
	lift = 1.8,
	empty = 3.7,
	down = 4.1,
	over = 4.9,
})
SessionShop.ROUND_COOLDOWN = 12 -- between rounds in one room

export type Refusal =
	"Unknown"
	| "NotKeepsake"
	| "Owned"
	| "TooPoor"
	| "Cooldown"
	| "Taken"
	| "Needs"
	| "NoUses"
	| "NoTable"
	| "RoundSoon"

-- What the room knows about a purchase: `taken` = another player owns this unique item;
-- `hasNeed` = the player has the item's `needs` category (for example a drink).
export type RoomState = { taken: boolean?, hasNeed: boolean? }

-- Whether a purchase may go ahead. owned: session (or an unfinished drink) or keepsake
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
	-- Session items once per visit; a drink again only after you finish it.
	-- Packs of plays ("uses") can be bought again any time.
	if item.kind ~= "uses" and (ownedSession or ownedKeepsake) then
		return false, "Owned", nil
	end
	if balance < item.price then
		return false, "TooPoor", item.price
	end
	return true, nil, item.price
end

-- Whether a round of `item` can be bought now. seated: players at the table; lastRound:
-- os.clock() of the room's last round (nil = none yet).
function SessionShop.checkRound(
	item: Item?,
	balance: number,
	seated: number,
	lastRound: number?,
	now: number
): (boolean, Refusal?, number?)
	if not item or not item.roundPrice then
		return false, "Unknown", nil
	end
	if seated < 1 then
		return false, "NoTable", nil
	end
	if lastRound and now - lastRound < SessionShop.ROUND_COOLDOWN then
		return false, "RoundSoon", nil
	end
	if balance < item.roundPrice then
		return false, "TooPoor", item.roundPrice
	end
	return true, nil, item.roundPrice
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
	NoTable = "Nobody is sitting at the table yet.",
	RoundSoon = "A round was just poured. Give it a few seconds.",
	NoUses = "You're out of those. Get more in the Chip shop.",
} :: { [string]: string })

return table.freeze(SessionShop)
