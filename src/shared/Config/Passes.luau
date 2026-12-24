--!strict
-- What the Robux shop sells: game passes, bought once and kept on the player's Roblox
-- account. They only unlock fixed looks and emotes. Chips and Credits are never sold.
--
-- To put one on sale: Creator Hub > HIGH ROLLERS > Monetization > Passes > Create pass, set
-- its price there, then copy its asset id into passId (docs/ROBUX-SHOP.md). While passId is
-- 0 the pass is hidden in the live game; Studio shows it with a free test button.

export type Pass = {
	id: string,
	passId: number,
	attribute: string, -- Player attribute that is true for owners
	name: string,
	description: string,
	art: string,
}

local Passes = {}

local list: { Pass } = {
	{
		id = "vip",
		passId = 0,
		attribute = "HR_VIP",
		name = "VIP",
		description = "An all-gold chair, all-gold chips, a gold aura that makes your chair shine and a VIP tag.",
		art = "crown",
	},
	{
		id = "emotes",
		passId = 0,
		attribute = "HR_EmoteWheel",
		name = "Emote Wheel",
		description = "Press G or the Emotes button for a wheel of 8 emotes, 4 of them only here. Use them as often as you like.",
		art = "smile",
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
