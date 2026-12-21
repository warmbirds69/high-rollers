--!strict
-- The chip shop in every room (Milestone 9). Prices are in Table Chips.
--   session  lasts until you leave the room server
--   timed    lasts `seconds`, then can be bought again
--   oneoff   plays once (reactions); `cooldown` seconds between uses
-- keepsakePrice: the item can also be bought as a Keepsake, saved to your profile and
-- shown in every server (nil = session only). Everything is cosmetic; nothing is random.
-- Colours are hex strings so this file loads in unit tests.

export type Category = string -- "nameplate" | "aura" | "reaction"
export type Kind = string -- "session" | "timed" | "oneoff"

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
	keepsakePrice: number?,
	colors: { string },
}

local GOLD = "#D4AF37"
local GOLD_SOFT = "#F1D27A"
local PURPLE = "#7B4FE0"
local PURPLE_SOFT = "#B08CFF"

local items: { Item } = {
	-- Nameplates: a glowing name tag above your head.
	{
		id = "nameplate_gold",
		category = "nameplate",
		name = "Gold Nameplate",
		description = "A glowing gold name tag above your head.",
		tier = "Common",
		price = 200,
		kind = "session",
		keepsakePrice = 1000,
		colors = { GOLD },
	},
	{
		id = "nameplate_neon",
		category = "nameplate",
		name = "Neon Nameplate",
		description = "A purple neon name tag that pulses.",
		tier = "Rare",
		price = 500,
		kind = "session",
		keepsakePrice = 2500,
		colors = { PURPLE_SOFT },
	},
	{
		id = "nameplate_shimmer",
		category = "nameplate",
		name = "Shimmer Nameplate",
		description = "A name tag with a moving gold-to-purple shimmer.",
		tier = "Exclusive",
		price = 1000,
		kind = "session",
		keepsakePrice = 5000,
		colors = { GOLD, PURPLE },
	},

	-- Auras: particles around your avatar.
	{
		id = "aura_golddust",
		category = "aura",
		name = "Gold Dust Aura",
		description = "Gold dust drifts around you.",
		tier = "Rare",
		price = 500,
		kind = "session",
		keepsakePrice = 2500,
		colors = { GOLD_SOFT },
	},
	{
		id = "aura_violetsmoke",
		category = "aura",
		name = "Violet Smoke Aura",
		description = "Low purple smoke curls around you.",
		tier = "Rare",
		price = 600,
		kind = "session",
		keepsakePrice = 3000,
		colors = { PURPLE },
	},
	{
		id = "aura_starfield",
		category = "aura",
		name = "Starfield Aura",
		description = "Tiny stars twinkle all around you.",
		tier = "Exclusive",
		price = 1200,
		kind = "session",
		keepsakePrice = 6000,
		colors = { "#FFFFFF", GOLD_SOFT },
	},

	-- Reactions: one-off effects everyone sees.
	{
		id = "reaction_confetti",
		category = "reaction",
		name = "Confetti",
		description = "A burst of confetti above you.",
		tier = "Common",
		price = 50,
		kind = "oneoff",
		cooldown = 5,
		colors = { GOLD, PURPLE_SOFT, "#FFFFFF" },
	},
	{
		id = "reaction_applause",
		category = "reaction",
		name = "Applause",
		description = "Clapping hands and gold sparks rise above you.",
		tier = "Common",
		price = 50,
		kind = "oneoff",
		cooldown = 5,
		colors = { GOLD_SOFT },
	},
	{
		id = "reaction_hearts",
		category = "reaction",
		name = "Hearts",
		description = "Hearts float up above you.",
		tier = "Common",
		price = 50,
		kind = "oneoff",
		cooldown = 5,
		colors = { "#E87896" },
	},
}

local SessionShop = {}

-- Categories in shop order, with the tab label and whether one item is worn at a time.
SessionShop.CATEGORIES = table.freeze({
	{ id = "nameplate", label = "Nameplates", worn = true },
	{ id = "aura", label = "Auras", worn = true },
	{ id = "reaction", label = "Reactions", worn = false },
})

-- Player attribute holding the worn item of each worn category ("" = none).
SessionShop.ATTRIBUTE = table.freeze({
	nameplate = "HR_Nameplate",
	aura = "HR_Aura",
} :: { [string]: string })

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

export type Refusal = "Unknown" | "NotKeepsake" | "Owned" | "TooPoor" | "Cooldown"

-- Whether a purchase may go ahead. owned: session or keepsake ownership of the item;
-- lastUsed: os.clock() of the last one-off use (nil = never).
function SessionShop.check(
	item: Item?,
	asKeepsake: boolean,
	balance: number,
	ownedSession: boolean,
	ownedKeepsake: boolean,
	lastUsed: number?,
	now: number
): (boolean, Refusal?, number?)
	if not item then
		return false, "Unknown", nil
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
	if item.kind == "session" and (ownedSession or ownedKeepsake) then
		return false, "Owned", nil
	end
	if item.kind == "oneoff" and lastUsed and now - lastUsed < (item.cooldown or 0) then
		return false, "Cooldown", nil
	end
	if balance < item.price then
		return false, "TooPoor", item.price
	end
	return true, nil, item.price
end

SessionShop.REFUSAL_TEXT = table.freeze({
	Unknown = "That item isn't in the shop.",
	NotKeepsake = "That item can't be kept.",
	Owned = "You already own that.",
	TooPoor = "You don't have enough chips yet.",
	Cooldown = "Give it a few seconds.",
} :: { [string]: string })

return table.freeze(SessionShop)
