--!strict
-- What the Robux shop sells: game passes, bought once and kept on the player's Roblox
-- account. They only unlock fixed looks and posting pictures. Chips and Credits are never sold.
--
-- To put one on sale: Creator Hub > HIGH ROLLERS > Monetization > Passes > Create pass, set
-- its price there, then copy its asset id into passId (docs/ROBUX-SHOP.md). While passId is
-- 0 the pass is hidden in the live game; while it's off sale there, the shop says "Coming
-- soon". Studio always has a free test button instead of a price.

export type Pass = {
	id: string,
	passId: number,
	attribute: string, -- Player attribute that is true for owners
	name: string,
	description: string,
	art: string?, -- nil = a drawn picture icon (UI/Components/PictureIcon)
}

local Passes = {}

local list: { Pass } = {
	{
		id = "vip",
		passId = 2133358512,
		attribute = "HR_VIP",
		name = "VIP",
		description = "An all-gold chair, all-gold chips, a gold deck of cards, a gold aura that makes your chair shine and a VIP tag.",
		art = "crown",
	},
	{
		-- Needs the game's 16+ age rating (docs/ROBUX-SHOP.md); set it back to 0 to switch
		-- pictures off everywhere.
		id = "pictures",
		passId = 2133217495,
		attribute = "HR_Pictures",
		name = "Pictures",
		description = "Post pictures from Roblox in the room chat and in comments on profiles, one a minute.",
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

return table.freeze(Passes)
