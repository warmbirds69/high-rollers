--!strict
-- Equipped social cosmetics (Config/Cosmetics), saved in the profile.
-- Each player's equipped ids live in Player attributes (HR_Border, HR_Frame, HR_Title)
-- so every client can draw them. Equipping is checked here against the player's own
-- profile stats; the client only asks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local ProfileService = require(script.Parent.ProfileService)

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

---------------------------------------------------------------- chip-shop keepsakes
-- Keepsakes (Config/SessionShop items kept for good) are worn in every server, so they
-- are applied here, in both places. HR_Keepsakes lists the owned ids (comma-separated)
-- for the owner's shop panel; HR_Nameplate / HR_Aura carry what is worn.

local function publishKeepsakes(player: Player, profile: ProfileSchema.Profile)
	player:SetAttribute("HR_Keepsakes", table.concat(profile.keepsakes.owned, ","))
end

function CosmeticsService.ownsKeepsake(player: Player, itemId: string): boolean
	local profile = ProfileService.get(player)
	return profile ~= nil and table.find(profile.keepsakes.owned, itemId) ~= nil
end

-- Records a keepsake bought in a room. Returns false while the profile isn't loaded.
function CosmeticsService.addKeepsake(player: Player, itemId: string): boolean
	local profile = ProfileService.get(player)
	if not profile then
		return false
	end
	if not table.find(profile.keepsakes.owned, itemId) then
		table.insert(profile.keepsakes.owned, itemId)
	end
	publishKeepsakes(player, profile)
	return true
end

-- Remembers which keepsake is worn in a category ("" = none) for the next server.
function CosmeticsService.setWornKeepsake(player: Player, category: string, itemId: string)
	local profile = ProfileService.get(player)
	if profile then
		if itemId == "" then
			profile.keepsakes.worn[category] = nil
		else
			profile.keepsakes.worn[category] = itemId
		end
	end
end

local function applyKeepsakes(player: Player, profile: ProfileSchema.Profile)
	publishKeepsakes(player, profile)
	for category, attribute in SessionShop.ATTRIBUTE do
		local id = profile.keepsakes.worn[category]
		local item = SessionShop.get(id)
		if item and item.category == category and table.find(profile.keepsakes.owned, item.id) then
			player:SetAttribute(attribute, item.id)
		end
	end
end

-- Shows what the profile has equipped, falling back to the default for any id that
-- is unknown or no longer unlocked.
local function applyProfile(player: Player, profile: ProfileSchema.Profile)
	local stats = ProfileService.stats(player) or ProfileSchema.summary(profile)
	for _, kind in Cosmetics.KINDS do
		local item = Cosmetics.resolve(kind, (profile.cosmetics :: any)[kind])
		if not Cosmetics.isUnlocked(item, stats) then
			item = Cosmetics.resolve(kind, nil)
		end
		setAttribute(player, kind, item.id)
	end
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
	if not Cosmetics.isUnlocked(item, stats) then
		return { ok = false, message = `Locked: {Cosmetics.requirement(item)}.` }
	end
	local stored = if item.id == Cosmetics.DEFAULT[item.kind] then "" else item.id;
	(profile.cosmetics :: any)[item.kind] = stored
	setAttribute(player, item.kind, item.id)
	return { ok = true }
end

function CosmeticsService.init()
	NetServer.handle("Cosmetics_Equip", equip)
end

function CosmeticsService.start()
	Players.PlayerAdded:Connect(applyDefaults)
	for _, player in Players:GetPlayers() do
		applyDefaults(player)
	end
	ProfileService.Loaded:Connect(applyProfile)
	ProfileService.Loaded:Connect(applyKeepsakes)
end

return CosmeticsService
