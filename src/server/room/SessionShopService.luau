--!strict
-- The Table Chips shop in this room (Config/SessionShop). Every rule is checked here:
-- the price against the chip balance (ChipService), owning an item once, cooldowns.
--   * Session items are owned until the player leaves (this server's memory only).
--   * Keepsakes are saved to the profile (CosmeticsService) and worn in every server.
--   * One-off reactions are played for everyone with Shop_Effect.
-- Worn items are Player attributes (SessionShop.ATTRIBUTE), drawn by every client.
-- HR_ShopOwned lists the session-owned ids (comma-separated) for the owner's panel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ProfileService = require(script.Parent.Parent.Common.ProfileService)
local CosmeticsService = require(script.Parent.Parent.Common.CosmeticsService)
local ChipService = require(script.Parent.ChipService)

local SessionShopService = {}

type Result = { ok: boolean, message: string? }

local owned: { [Player]: { [string]: boolean } } = {}
local lastUsed: { [Player]: { [string]: number } } = {}

local function publishOwned(player: Player)
	local ids = {}
	local set: { [string]: boolean } = owned[player] or {}
	for id in set do
		table.insert(ids, id)
	end
	table.sort(ids)
	player:SetAttribute("HR_ShopOwned", table.concat(ids, ","))
end

local function ownsSession(player: Player, id: string): boolean
	local set = owned[player]
	return set ~= nil and set[id] == true
end

local function wear(player: Player, item: SessionShop.Item)
	local attribute = SessionShop.ATTRIBUTE[item.category]
	if attribute then
		player:SetAttribute(attribute, item.id)
		if CosmeticsService.ownsKeepsake(player, item.id) then
			CosmeticsService.setWornKeepsake(player, item.category, item.id)
		end
	end
end

local function buy(player: Player, request: { itemId: string, keepsake: boolean }): Result
	local item = SessionShop.get(request.itemId)
	if request.keepsake and not ProfileService.get(player) then
		return { ok = false, message = "Your profile is still loading. Keepsakes need it to save." }
	end
	local now = os.clock()
	local uses = lastUsed[player]
	local ok, reason, price = SessionShop.check(
		item,
		request.keepsake,
		ChipService.balance(player),
		ownsSession(player, request.itemId),
		CosmeticsService.ownsKeepsake(player, request.itemId),
		uses and uses[request.itemId],
		now
	)
	if not ok or not item or not price then
		local message = SessionShop.REFUSAL_TEXT[reason or "Unknown"]
		if reason == "TooPoor" and price then
			message = `You need {ChipRules.format(price - ChipService.balance(player))} more chips.`
		end
		return { ok = false, message = message }
	end
	if not ChipService.spend(player, price) then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.TooPoor }
	end

	if request.keepsake then
		CosmeticsService.addKeepsake(player, item.id)
	elseif item.kind == "session" then
		(owned[player] :: any)[item.id] = true
		publishOwned(player)
	end

	if item.kind == "oneoff" then
		(lastUsed[player] :: any)[item.id] = now
		NetServer.fireAll("Shop_Effect", player.UserId, item.id)
	else
		wear(player, item)
		local verb = if request.keepsake then "kept" else "bought"
		NetServer.fireAll("Shop_Announce", `{player.DisplayName} {verb} the {item.name}`)
	end
	Log.info("Shop", `{player.Name} {if request.keepsake then "kept" else "bought"} {item.id} for {price}`)
	return { ok = true }
end

local function equip(player: Player, request: { category: string, itemId: string }): Result
	local attribute = SessionShop.ATTRIBUTE[request.category]
	if not attribute then
		return { ok = false, message = "That can't be worn." }
	end
	if request.itemId == "" then
		player:SetAttribute(attribute, nil)
		CosmeticsService.setWornKeepsake(player, request.category, "")
		return { ok = true }
	end
	local item = SessionShop.get(request.itemId)
	if not item or item.category ~= request.category then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.Unknown }
	end
	if not ownsSession(player, item.id) and not CosmeticsService.ownsKeepsake(player, item.id) then
		return { ok = false, message = "Buy it first." }
	end
	wear(player, item)
	return { ok = true }
end

function SessionShopService.init()
	NetServer.handle("Shop_Buy", buy)
	NetServer.handle("Shop_Equip", equip)
	local function onJoin(player: Player)
		owned[player] = {}
		lastUsed[player] = {}
		publishOwned(player)
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
end

function SessionShopService.start()
	Players.PlayerRemoving:Connect(function(player)
		owned[player] = nil
		lastUsed[player] = nil
	end)
end

return SessionShopService
