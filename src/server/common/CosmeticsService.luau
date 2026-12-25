--!strict
-- Equipped social cosmetics (Config/Cosmetics), saved in the profile.
-- Each player's equipped ids live in Player attributes (HR_Border, HR_Frame, HR_Title)
-- so every client can draw them. Equipping is checked here against the player's own
-- profile stats and what they bought with Credits (Cosmetics_Buy); the client only asks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local EconomyRules = require(ReplicatedStorage.Shared.Economy.EconomyRules)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ProfileService = require(script.Parent.ProfileService)
local EconomyService = require(script.Parent.EconomyService)
local PassService = require(script.Parent.PassService)

local CosmeticsService = {}

type Result = { ok: boolean, message: string? }

local function setAttribute(player: Player, kind: Cosmetics.Kind, id: string)
	player:SetAttribute(Cosmetics.ATTRIBUTE[kind], id)
end

local function applyDefaults(player: Player)
	for _, kind in Cosmetics.KINDS do
		setAttribute(player, kind, Cosmetics.DEFAULT[kind])
	end
end

---------------------------------------------------------------- chip-shop items
-- Items bought in the chip shop (Config/SessionShop) are kept for good and worn in every
-- server, so they are applied here, in both places. HR_ShopItems lists the owned ids
-- (comma-separated) for the owner's shop panel; SessionShop.ATTRIBUTE has what is worn.

local function publishItems(player: Player, profile: ProfileSchema.Profile)
	player:SetAttribute("HR_ShopItems", table.concat(profile.keepsakes.owned, ","))
end

function CosmeticsService.ownsItem(player: Player, itemId: string): boolean
	local item = SessionShop.get(itemId)
	if item and item.pass then
		return Passes.owns(player, item.pass)
	end
	local profile = ProfileService.get(player)
	return profile ~= nil and table.find(profile.keepsakes.owned, itemId) ~= nil
end

-- Records an item bought in the chip shop. Returns false while the profile isn't loaded.
function CosmeticsService.addItem(player: Player, itemId: string): boolean
	local profile = ProfileService.get(player)
	if not profile then
		return false
	end
	if not table.find(profile.keepsakes.owned, itemId) then
		table.insert(profile.keepsakes.owned, itemId)
	end
	publishItems(player, profile)
	return true
end

-- Remembers which item is worn in a category ("" = none) for the next server.
function CosmeticsService.setWornItem(player: Player, category: string, itemId: string)
	local profile = ProfileService.get(player)
	if profile then
		if itemId == "" then
			profile.keepsakes.worn[category] = nil
		else
			profile.keepsakes.worn[category] = itemId
		end
	end
end

-- Puts on an item that is kept for good, or takes the category off (itemId = "").
function CosmeticsService.equipItem(player: Player, category: string, itemId: string): Result
	local attribute = SessionShop.ATTRIBUTE[category]
	if not attribute then
		return { ok = false, message = "That can't be worn." }
	elseif not ProfileService.get(player) then
		return { ok = false, message = "Your profile is still loading." }
	elseif itemId == "" then
		player:SetAttribute(attribute, nil)
		CosmeticsService.setWornItem(player, category, "")
		return { ok = true }
	end
	local item = SessionShop.get(itemId)
	if not item or item.category ~= category then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.Unknown }
	elseif not CosmeticsService.ownsItem(player, itemId) then
		return {
			ok = false,
			message = if item.pass then "That comes with a pass in the Robux shop." else "Buy it first.",
		}
	end
	player:SetAttribute(attribute, itemId)
	CosmeticsService.setWornItem(player, category, itemId)
	return { ok = true }
end

-- Whether someone else in this server already shows this one-per-room item.
local function isTaken(player: Player, item: SessionShop.Item): boolean
	if item.unique then
		for _, other in Players:GetPlayers() do
			if other ~= player and other:GetAttribute(SessionShop.ATTRIBUTE[item.category]) == item.id then
				return true
			end
		end
	end
	return false
end

local function applyItems(player: Player, profile: ProfileSchema.Profile)
	SessionShop.replaceRetired(profile.keepsakes)
	publishItems(player, profile)
	for category, attribute in SessionShop.ATTRIBUTE do
		local item = SessionShop.get(profile.keepsakes.worn[category])
		if
			item
			and item.category == category
			and CosmeticsService.ownsItem(player, item.id)
			and not isTaken(player, item)
		then
			player:SetAttribute(attribute, item.id)
		end
	end
end

---------------------------------------------------------------- borders, frames and titles

local function publishBought(player: Player, profile: ProfileSchema.Profile)
	player:SetAttribute(Cosmetics.BOUGHT_ATTRIBUTE, table.concat(profile.clubItems, ","))
end

-- Shows what the profile has equipped, falling back to the default for any id that
-- is unknown or no longer unlocked.
local function applyProfile(player: Player, profile: ProfileSchema.Profile)
	local stats = ProfileService.stats(player) or ProfileSchema.summary(profile)
	publishBought(player, profile)
	for _, kind in Cosmetics.KINDS do
		local item = Cosmetics.resolve(kind, (profile.cosmetics :: any)[kind])
		if not Cosmetics.isUnlocked(item, stats, profile.clubItems) then
			item = Cosmetics.resolve(kind, nil)
		end
		setAttribute(player, kind, item.id)
	end
end

local function wear(player: Player, profile: ProfileSchema.Profile, item: Cosmetics.Item)
	local stored = if item.id == Cosmetics.DEFAULT[item.kind] then "" else item.id;
	(profile.cosmetics :: any)[item.kind] = stored
	setAttribute(player, item.kind, item.id)
end

local function equip(player: Player, request: { kind: Cosmetics.Kind, id: string }): Result
	local stats = ProfileService.stats(player)
	local profile = ProfileService.get(player)
	if not stats or not profile then
		return { ok = false, message = "Your profile is still loading." }
	end
	local item = Cosmetics.get(request.id)
	if not item or item.kind ~= request.kind then
		return { ok = false, message = "That item doesn't exist." }
	end
	if not Cosmetics.isUnlocked(item, stats, profile.clubItems) then
		return { ok = false, message = `Locked: {Cosmetics.requirement(item)}.` }
	end
	wear(player, profile, item)
	return { ok = true }
end

-- The Credits shop: buys an item for good and puts it on.
local function buy(player: Player, id: string): Result
	local profile = ProfileService.get(player)
	if not profile then
		return { ok = false, message = "Your Credits are still loading. Try again in a moment." }
	end
	local item = Cosmetics.get(id)
	local credits = profile.economy.credits
	local ok, reason, price = Cosmetics.checkBuy(item, credits, profile.clubItems)
	if not ok or not item or not price or not EconomyService.spendCredits(player, price) then
		if reason == "Owned" then
			return { ok = false, message = "You already own that." }
		elseif reason == "TooPoor" and price then
			return { ok = false, message = `You need {EconomyRules.format(price - credits)} more Credits.` }
		end
		return { ok = false, message = "That item isn't in the shop." }
	end
	table.insert(profile.clubItems, item.id)
	publishBought(player, profile)
	wear(player, profile, item)
	NetServer.fireAll("Shop_Announce", `{player.DisplayName} bought the {item.name} {item.kind}`)
	Log.info("Shop", `{player.Name} bought {item.id} for {price} Credits`)
	return { ok = true }
end

function CosmeticsService.init()
	NetServer.handle("Cosmetics_Equip", equip)
	NetServer.handle("Cosmetics_Buy", buy)
end

function CosmeticsService.start()
	Players.PlayerAdded:Connect(applyDefaults)
	for _, player in Players:GetPlayers() do
		applyDefaults(player)
	end
	ProfileService.Loaded:Connect(applyProfile)
	ProfileService.Loaded:Connect(applyItems)
	-- Pass ownership can arrive after the profile: put on the pass items they wear.
	PassService.Granted:Connect(function(player: Player)
		local profile = ProfileService.get(player)
		if profile then
			applyItems(player, profile)
		end
	end)
end

return CosmeticsService
