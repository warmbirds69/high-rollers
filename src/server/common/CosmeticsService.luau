--!strict
-- Equipped social cosmetics (Config/Cosmetics), saved in the profile.
-- Each player's equipped ids live in Player attributes (HR_Border, HR_Frame, HR_Title)
-- so every client can draw them. Equipping is checked here against the player's own
-- profile stats; the client only asks.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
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
end

return CosmeticsService
