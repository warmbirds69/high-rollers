--!strict
-- Pictures players post (Shared/Social/PictureRules), in both places: who may post and see
-- them, whether an asset id really is a picture, and the search for pictures. BoardService uses it for profile
-- comments and ChatPictures for the room chat.
--
-- Posting needs the "pictures" pass. Posting and seeing both need Roblox to allow content
-- sharing for that player (PolicyService); clients read that from the Player attribute
-- PictureRules.ALLOWED_ATTRIBUTE.

local InsertService = game:GetService("InsertService")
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
local MAX_SEARCHES = 200
local SEARCH_SECONDS = 600 -- how long found pictures are reused

local known: { [number]: boolean } = {} -- asset id -> is a picture
local knownCount = 0

type Found = { ids: { number }, more: boolean, at: number }
local searches: { [string]: Found } = {}
local searchCount = 0

local function learn(id: number, isPicture: boolean)
	if known[id] ~= nil then
		return
	elseif knownCount >= MAX_KNOWN then
		table.clear(known)
		knownCount = 0
	end
	known[id] = isPicture
	knownCount += 1
end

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

-- Whether Roblox lets this player share and see players' content (IsContentSharingAllowed).
-- Until Roblox has answered, and if it never does, the answer is no.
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
		learn(id, isPicture)
	end
	return if isPicture then nil else "That ID isn't a picture. Use the ID of a decal or an image."
end

-- The free decals on Roblox that match, from Roblox's own search. nil = it can't be reached.
local function search(words: string, page: number): Found?
	local key = `{page} {words:lower()}`
	local found = searches[key]
	if found and os.clock() - found.at < SEARCH_SECONDS then
		return found
	end
	local ok, result = pcall(function()
		return InsertService:GetFreeDecalsAsync(words, page - 1)
	end)
	local list = if ok
			and type(result) == "table"
			and type(result[1]) == "table"
		then result[1].Results
		else nil
	if type(list) ~= "table" then
		Log.warn("Picture", `search failed: {result}`)
		return nil
	end
	local ids: { number } = {}
	for _, item in list do
		local id = tonumber(item.AssetId)
		if id and not table.find(ids, id) then
			table.insert(ids, id)
			learn(id, true)
		end
	end
	local fresh = {
		ids = ids,
		more = #list >= PictureRules.PAGE_SIZE and page < PictureRules.MAX_PAGE,
		at = os.clock(),
	}
	if searchCount >= MAX_SEARCHES then
		table.clear(searches)
		searchCount = 0
	end
	searches[key] = fresh
	searchCount += 1
	return fresh
end

function PictureService.init()
	NetServer.handle("Picture_Search", function(player: Player, request: { words: string, page: number }): any
		local problem = PictureService.problem(player)
		if problem then
			return { ok = false, message = problem }
		end
		local found = search(request.words, request.page)
		if not found then
			return { ok = false, message = "Roblox's picture search isn't answering. Try again in a moment." }
		end
		return { ok = true, ids = found.ids, more = found.more }
	end)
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
