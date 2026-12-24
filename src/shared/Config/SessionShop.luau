--!strict
-- The chip shop in every room (Milestone 9). Prices are in Table Chips.
--   keep     yours for good: saved to your profile and worn in every server
--   sips     a drink with `sips` gulps in it; it's gone when you finish it or leave, then
--            can be bought again
--   uses     a pack of `uses` plays (emotes), fired from the left rail;
--            `cooldown` seconds between plays. Unused plays are saved.
-- Prices are set against what a room pays (Room/ChipRules): up to 300 chips an hour for being
-- there, plus House Prizes of 100 and up. So a Common item takes about half an hour, a Rare
-- one to two hours, an Exclusive three to five and the Legendary throne an evening or two.
-- Everything is cosmetic; nothing is random.
-- unique: only one on show per room server (Legendary); while someone there wears it, nobody
-- else in that room can buy or wear it.
-- needs: a worn category the player must have first (for example "drink").
-- Drinks are soda and grape juice, in name, look and text: Roblox allows alcohol, and acting
-- drunk, only in 18+ experiences. So no beer, champagne or "shots" in here.
-- roundPrice: what a round of that drink costs. Everyone at the table gets one and drinks it
-- on the spot; drinks they already hold are untouched.
-- Colours are hex strings so this file loads in unit tests.

export type Category = string -- "seat" | "drink" | "nameplate" | "aura" | "entrance" | "reaction"
export type Kind = string -- "keep" | "sips" | "uses"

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
	unique: boolean?,
	needs: string?,
	symbol: string?, -- the emoji of an emote
	pass: string?, -- only for owners of this Config/Passes pass, and not sold for chips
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
		description = "A purple velvet seashell, piped in gold.",
		tier = "Common",
		price = 150,
		kind = "keep",
		colors = { "#5A2E9A", GOLD },
	},
	{
		id = "seat_vip",
		category = "seat",
		name = "VIP Lounge Seat",
		description = "A buttoned black leather wingback with a glowing gold edge.",
		tier = "Rare",
		price = 400,
		kind = "keep",
		colors = { "#18161C", GOLD },
	},
	{
		id = "seat_goldthrone",
		category = "seat",
		name = "Gold Throne",
		description = "Towering gold pipes around a buttoned purple back.",
		tier = "Exclusive",
		price = 1200,
		kind = "keep",
		colors = { GOLD, PURPLE },
	},
	{
		id = "seat_royal",
		category = "seat",
		name = "Royal Throne",
		description = "A jeweled velvet throne under a giant crown, with its own spotlight. Only one per room at a time.",
		tier = "Legendary",
		price = 3000,
		kind = "keep",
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
		price = 15,
		kind = "sips",
		sips = 1,
		roundPrice = 50,
		colors = { "#DEEEFA", GOLD },
	},
	{
		id = "drink_soda",
		category = "drink",
		name = "Frosty Soda Mug",
		description = "A huge glass mug of ice-cold soda with a foamy head. 8 big chugs.",
		tier = "Rare",
		price = 50,
		kind = "sips",
		sips = 8,
		roundPrice = 150,
		colors = { "#6B3A1E", "#F4E6C8" },
	},
	{
		id = "drink_grape",
		category = "drink",
		name = "Sparkling Grape Juice",
		description = "A huge gold-topped bottle of sparkling grape juice. 16 big chugs.",
		tier = "Exclusive",
		price = 100,
		kind = "sips",
		sips = 16,
		roundPrice = 300,
		colors = { "#7B2FBF", GOLD },
	},

	-- Flair: nameplates, auras and entrances.
	{
		id = "nameplate_gold",
		category = "nameplate",
		name = "Gold Nameplate",
		description = "A glowing gold name tag above your head.",
		tier = "Common",
		price = 100,
		kind = "keep",
		colors = { GOLD },
	},
	{
		id = "nameplate_neon",
		category = "nameplate",
		name = "Neon Nameplate",
		description = "A purple neon name tag that pulses.",
		tier = "Rare",
		price = 300,
		kind = "keep",
		colors = { PURPLE_SOFT },
	},
	{
		id = "nameplate_shimmer",
		category = "nameplate",
		name = "Shimmer Nameplate",
		description = "A name tag with a moving gold-to-purple shimmer.",
		tier = "Exclusive",
		price = 1000,
		kind = "keep",
		colors = { GOLD, PURPLE },
	},
	{
		id = "aura_fart",
		category = "aura",
		name = "Fart Aura",
		description = "Silent but green: a puff of smoke from your seat at random moments.",
		tier = "Common",
		price = 200,
		kind = "keep",
		colors = { "#8CCB3C" },
	},
	{
		id = "aura_fire",
		category = "aura",
		name = "Fire Aura",
		description = "Flames burn round the back of your chair.",
		tier = "Rare",
		price = 600,
		kind = "keep",
		colors = { "#FF8A2A", "#E23410" },
	},
	{
		id = "aura_galaxy",
		category = "aura",
		name = "Galaxy Aura",
		description = "Comets, planets and stars orbit your seat.",
		tier = "Exclusive",
		price = 1500,
		kind = "keep",
		colors = { "#9660FF", "#5496FF" },
	},
	{
		id = "entrance_spotlight",
		category = "entrance",
		name = "Spotlight Entrance",
		description = "Each time you take a table seat: a spotlight, a gold burst and a chime.",
		tier = "Rare",
		price = 500,
		kind = "keep",
		colors = { GOLD_SOFT },
	},
	{
		id = "entrance_confetti",
		category = "entrance",
		name = "Confetti Entrance",
		description = "Two gold cannons fire confetti and ribbons as you take a table seat.",
		tier = "Rare",
		price = 600,
		kind = "keep",
		colors = { GOLD, PURPLE_SOFT },
	},
	{
		id = "entrance_lightning",
		category = "entrance",
		name = "Lightning Strike Entrance",
		description = "A storm gathers and lightning strikes behind you as you take a table seat.",
		tier = "Exclusive",
		price = 1500,
		kind = "keep",
		colors = { "#F0F4FF", "#8074FF" },
	},

	-- Emotes: packs of 5 plays everyone sees, fired from the left rail.
	{
		id = "reaction_confetti",
		category = "reaction",
		name = "Confetti",
		description = "5 bursts of confetti above you.",
		tier = "Common",
		price = 40,
		kind = "uses",
		uses = 5,
		icon = "star",
		cooldown = 5,
		symbol = "🎉",
		colors = { GOLD, PURPLE_SOFT, "#FFFFFF" },
	},
	{
		id = "reaction_applause",
		category = "reaction",
		name = "Applause",
		description = "5 rounds of clapping hands and gold sparks.",
		tier = "Common",
		price = 40,
		kind = "uses",
		uses = 5,
		icon = "hand",
		cooldown = 5,
		symbol = "👏",
		colors = { GOLD_SOFT },
	},
	{
		id = "reaction_hearts",
		category = "reaction",
		name = "Hearts",
		description = "5 bunches of hearts floating up above you.",
		tier = "Common",
		price = 40,
		kind = "uses",
		uses = 5,
		icon = "smile",
		cooldown = 5,
		symbol = "❤",
		colors = { "#E87896" },
	},
	{
		id = "reaction_sick",
		category = "reaction",
		name = "Throw Up",
		description = "5 times feeling sick: a green face and a splash. Use when someone says something gross.",
		tier = "Common",
		price = 40,
		kind = "uses",
		uses = 5,
		icon = "triangle-alert",
		cooldown = 5,
		symbol = "🤮",
		colors = { "#7CC242" },
	},

	-- Emotes only on the Emote Wheel (Robux pass).
	{
		id = "reaction_laugh",
		category = "reaction",
		name = "Laugh",
		description = "Crying with laughter.",
		tier = "Exclusive",
		price = 0,
		kind = "uses",
		cooldown = 5,
		symbol = "😂",
		pass = "emotes",
		colors = { "#FFD23D" },
	},
	{
		id = "reaction_shock",
		category = "reaction",
		name = "Shock",
		description = "You did not see that coming.",
		tier = "Exclusive",
		price = 0,
		kind = "uses",
		cooldown = 5,
		symbol = "😱",
		pass = "emotes",
		colors = { "#4FA8FF" },
	},
	{
		id = "reaction_fire",
		category = "reaction",
		name = "Fire",
		description = "That was hot.",
		tier = "Exclusive",
		price = 0,
		kind = "uses",
		cooldown = 5,
		symbol = "🔥",
		pass = "emotes",
		colors = { "#FF6A3D" },
	},
	{
		id = "reaction_crown",
		category = "reaction",
		name = "Crown",
		description = "Bow down.",
		tier = "Exclusive",
		price = 0,
		kind = "uses",
		cooldown = 5,
		symbol = "👑",
		pass = "emotes",
		colors = { GOLD_SOFT },
	},

	-- VIP (Robux pass).
	{
		id = "seat_vipgold",
		category = "seat",
		name = "VIP Gold Chair",
		description = "Solid gold with spread wings, diamonds and a crown.",
		tier = "Legendary",
		price = 0,
		kind = "keep",
		pass = "vip",
		colors = { GOLD, GOLD_SOFT },
	},
	{
		id = "chips_vipgold",
		category = "chips",
		name = "Gold Chips",
		description = "Every chip in your towers turns gold.",
		tier = "Legendary",
		price = 0,
		kind = "keep",
		pass = "vip",
		colors = { GOLD_SOFT, GOLD },
	},
	{
		id = "aura_vipgold",
		category = "aura",
		name = "Gold Aura",
		description = "Makes your chair shine.",
		tier = "Legendary",
		price = 0,
		kind = "keep",
		pass = "vip",
		colors = { GOLD_SOFT },
	},
	{
		id = "nameplate_vip",
		category = "nameplate",
		name = "VIP Tag",
		description = "A VIP tag above your head.",
		tier = "Legendary",
		price = 0,
		kind = "keep",
		pass = "vip",
		colors = { GOLD, PURPLE },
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

-- Items that left the shop -> the item their owners have instead (applied as profiles load).
SessionShop.REPLACED = table.freeze({
	aura_golddust = "aura_fire",
	aura_starfield = "aura_galaxy",
	entrance_redcarpet = "entrance_lightning",
} :: { [string]: string })

-- Player attribute holding the worn item of each worn category ("" = none).
SessionShop.ATTRIBUTE = table.freeze({
	seat = "HR_SeatStyle",
	drink = "HR_Drink",
	nameplate = "HR_Nameplate",
	aura = "HR_Aura",
	entrance = "HR_Entrance",
	chips = "HR_ChipStyle",
} :: { [string]: string })

-- Player attribute with the chugs left in the drink in your hand.
SessionShop.SIPS_ATTRIBUTE = "HR_DrinkSips"
-- Player attribute with the id of the drink they bought and haven't finished.
SessionShop.DRINK_ATTRIBUTE = "HR_DrinkBought"

local byId: { [string]: Item } = {}
for _, item in items do
	byId[item.id] = item
end

SessionShop.items = table.freeze(items)

-- Swaps retired items for what their owners get instead (SessionShop.REPLACED), in place.
function SessionShop.replaceRetired(items: { owned: { string }, worn: { [string]: string } })
	for i = #items.owned, 1, -1 do
		local new = SessionShop.REPLACED[items.owned[i]]
		if new then
			if table.find(items.owned, new) then
				table.remove(items.owned, i)
			else
				items.owned[i] = new
			end
		end
	end
	for category, id in items.worn do
		items.worn[category] = SessionShop.REPLACED[id] or id
	end
end

function SessionShop.get(id: any): Item?
	return if type(id) == "string" then byId[id] else nil
end

-- What the chip shop sells in a category.
function SessionShop.inCategory(category: string): { Item }
	local result = {}
	for _, item in items do
		if item.category == category and not item.pass then
			table.insert(result, item)
		end
	end
	return result
end

-- What a pass gives its owners to wear.
function SessionShop.ofPass(pass: string): { Item }
	local result = {}
	for _, item in items do
		if item.pass == pass and item.kind == "keep" then
			table.insert(result, item)
		end
	end
	return result
end

-- The Emote Wheel, in order around the ring.
function SessionShop.wheel(): { Item }
	local result = {}
	for _, item in items do
		if item.category == "reaction" then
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
	| "Owned"
	| "TooPoor"
	| "Cooldown"
	| "Taken"
	| "Needs"
	| "NoUses"
	| "NoTable"
	| "RoundSoon"

-- What the room knows about a purchase: `taken` = another player here wears this unique item;
-- `hasNeed` = the player has the item's `needs` category (for example a drink).
export type RoomState = { taken: boolean?, hasNeed: boolean? }

-- Whether a purchase may go ahead. owned: the player has this item (for a drink: it's still
-- in their hand).
function SessionShop.check(
	item: Item?,
	balance: number,
	owned: boolean,
	room: RoomState?
): (boolean, Refusal?, number?)
	if not item or item.pass then
		return false, "Unknown", nil -- pass items aren't sold for chips
	end
	if item.unique and room and room.taken then
		return false, "Taken", nil
	end
	-- Wearables once, a drink again only after you finish it, packs of plays any time.
	if item.kind ~= "uses" and owned then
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

-- Whether a "uses" item can be played now: plays left (math.huge for Emote Wheel owners),
-- the cooldown, and its `needs`.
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
