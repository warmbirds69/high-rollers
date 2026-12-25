--!strict
-- The shop on the menu screen: wearing what you own, saved for every room. Buying with chips and
-- drinks need a room (room/SessionShopService); Credits items are CosmeticsService's.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local CosmeticsService = require(script.Parent.Parent.Common.CosmeticsService)

local LoungeShop = {}

function LoungeShop.init()
	NetServer.handle("Shop_Equip", function(player: Player, request: { category: string, itemId: string })
		return CosmeticsService.equipItem(player, request.category, request.itemId)
	end)
	for _, name in { "Shop_Buy", "Shop_Round", "Shop_Use" } do
		NetServer.handle(name, function(): any
			return { ok = false, message = "Join a room first." }
		end)
	end
end

return LoungeShop
