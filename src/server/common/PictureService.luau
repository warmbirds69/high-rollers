--!strict
-- Pictures players post (Shared/Social/PictureRules), in both places: who may post and see
-- them, and whether an asset id really is a picture. BoardService uses it for profile
-- comments and ChatPictures for the room chat.
--
-- Posting needs the "pictures" pass. Posting and seeing both need Roblox to allow content
-- sharing for that player (PolicyService); clients read that from the Player attribute
-- PictureRules.ALLOWED_ATTRIBUTE.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)

local PictureService = {}

local TRIES = 4
local MAX_KNOWN = 500

local known: { [number]: boolean } = {} -- asset id -> is a picture
local knownCount = 0

local function askPolicy(player: Player)
	for try = 1, TRIES do
		local ok, info = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		if not player.Parent then
			return
		elseif ok and type(info) == "table" then
			player:SetAttribute(PictureRules.ALLOWED_ATTRIBUTE, info.IsContentSharingAllowed == true)
			return
		end
		Log.warn("Picture", `policy for {player.Name} failed ({try}/{TRIES}): {info}`)
		task.wait(2 ^ try)
	end
end

-- Until Roblox has answered, the answer is no.
function PictureService.maySee(player: Player): boolean
	return player:GetAttribute(PictureRules.ALLOWED_ATTRIBUTE) == true
end

-- nil = this player may post pictures, otherwise why not.
function PictureService.problem(player: Player): string?
	if not PictureService.maySee(player) then
		return "Roblox doesn't allow sharing pictures on your account."
	elseif not Passes.owns(player, PictureRules.PASS) then
		return "You need the Pictures pass for that."
	end
	return nil
end

-- nil = the id is an Image or a Decal, otherwise why it can't be used. Yields.
function PictureService.check(id: number): string?
	local isPicture = known[id]
	if isPicture == nil then
		local ok, info = pcall(function()
			return (MarketplaceService :: any):GetProductInfoAsync(id, Enum.InfoType.Asset)
		end)
		if not ok or type(info) ~= "table" then
			-- Also how Roblox answers for an id that doesn't exist, so it isn't remembered.
			return "Roblox couldn't find that picture. Check the ID and try again."
		end
		isPicture = PictureRules.isPictureType(info.AssetTypeId)
		if knownCount >= MAX_KNOWN then
			table.clear(known)
			knownCount = 0
		end
		known[id] = isPicture
		knownCount += 1
	end
	return if isPicture then nil else "That ID isn't a picture. Use the ID of a decal or an image."
end

function PictureService.init()
	NetServer.handle("Picture_Check", function(player: Player, id: number): any
		local problem = PictureService.problem(player) or PictureService.check(id)
		return { ok = problem == nil, message = problem }
	end)
end

function PictureService.start()
	local function onJoin(player: Player)
		if RunService:IsStudio() then
			player:SetAttribute(PictureRules.ALLOWED_ATTRIBUTE, true)
		else
			task.spawn(askPolicy, player)
		end
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
end

return PictureService
