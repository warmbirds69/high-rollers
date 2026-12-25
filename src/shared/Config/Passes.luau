--!strict
-- What the Robux shop sells: game passes, bought once and kept on the player's Roblox
-- account. They only unlock fixed looks and posting pictures. Chips and Credits are never sold.
--
-- To put one on sale: Creator Hub > HIGH ROLLERS > Monetization > Passes > Create pass, set
-- its price there, then copy its asset id into passId (docs/ROBUX-SHOP.md). While passId is
-- 0 the pass is hidden in the live game; while it's off sale there, the shop says "Coming
-- soon". Studio always has a free test button instead of a price.

export type Perk = { art: string?, text: string } -- art nil = the drawn picture icon

export type Pass = {
	id: string,
	passId: number,
	attribute: string, -- Player attribute that is true for owners
	name: string,
	description: string,
	image: number, -- the pass's own picture on Roblox
	perks: { Perk }, -- the lines on its shop card: only what buyers really get
	newUntil: number, -- os.time() when the shop stops calling it NEW
}

local Passes = {}

-- Both came out on 24 and 25 December 2026, and count as new for two weeks.
local NEW_UNTIL = 1799366400 -- 8 January 2027

local list: { Pass } = {
	{
		id = "vip",
		passId = 2133358512,
		attribute = "HR_VIP",
		name = "VIP",
		description = "An all-gold chair, all-gold chips, a gold deck of cards, a gold aura that makes your chair shine and a VIP tag.",
		image = 107465498265078,
		perks = {
			{ art = "seat", text = "Winged gold chair" },
			{ art = "chip", text = "All your chips in gold" },
			{ art = "cards", text = "Gold deck of cards" },
			{ art = "aura", text = "Shining gold aura" },
			{ art = "nametag", text = "VIP tag above you" },
		},
		newUntil = NEW_UNTIL,
	},
	{
		-- Needs the game's 16+ age rating (docs/ROBUX-SHOP.md); set it back to 0 to switch
		-- pictures off everywhere.
		id = "pictures",
		passId = 2133217495,
		attribute = "HR_Pictures",
		name = "Pictures",
		description = "Post pictures from Roblox in the room chat and in comments on profiles, one a minute. With VIP, also on the back of your cards.",
		image = 97900901200147,
		perks = {
			{ text = "Post in the room chat" },
			{ art = "chat", text = "Post in comments" },
			{ art = "star", text = "Search by word" },
			{ art = "smile", text = "One picture a minute" },
			{ art = "cards", text = "Card backs, with VIP" },
		},
		newUntil = NEW_UNTIL,
	},
}
Passes.list = table.freeze(list)

function Passes.get(id: any): Pass?
	for _, pass in Passes.list do
		if pass.id == id then
			return pass
		end
	end
	return nil
end

function Passes.byPassId(passId: number): Pass?
	if passId <= 0 then
		return nil
	end
	for _, pass in Passes.list do
		if pass.passId == passId then
			return pass
		end
	end
	return nil
end

function Passes.owns(player: Player, id: string): boolean
	local pass = Passes.get(id)
	return pass ~= nil and player:GetAttribute(pass.attribute) == true
end

function Passes.isNew(pass: Pass, now: number): boolean
	return now < pass.newUntil
end

return table.freeze(Passes)
