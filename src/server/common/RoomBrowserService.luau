--!strict
-- Serves the room browser in both places (Lounge and rooms), so the Servers button
-- works everywhere: live counts per game, public rooms per game, and joining one.
-- Lists are cached for a few seconds and shared by everyone on this server, so a full
-- server refreshing its browsers costs MemoryStore one read per game, not one per player.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Activities = require(ReplicatedStorage.Shared.Config.Activities)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local RoomRecords = require(script.Parent.RoomRecords)
local RoomIndex = require(script.Parent.RoomIndex)
local Teleporter = require(script.Parent.Teleporter)

local RoomBrowserService = {}

type Result = { ok: boolean, message: string? }

local LIST_CACHE_SECONDS = 5
local listCache: { [string]: { at: number, entries: { RoomIndex.Entry } } } = {}
local busy: { [Player]: boolean } = {}

local function fail(message: string): Result
	return { ok = false, message = message }
end

local function listRooms(activityId: string): { RoomIndex.Entry }?
	local cached = listCache[activityId]
	if cached and os.clock() - cached.at < LIST_CACHE_SECONDS then
		return cached.entries
	end
	local entries = RoomIndex.list(activityId)
	if entries then
		listCache[activityId] = { at = os.clock(), entries = entries }
		return entries
	end
	-- MemoryStore hiccup: a slightly old list beats an error.
	return if cached then cached.entries else nil
end

export type GameSummary = { activityId: string, rooms: number, players: number }

local function summarizeGames(): { GameSummary }?
	local summaries: { GameSummary } = {}
	for activityId in Activities.byId do
		local entries = listRooms(activityId)
		if not entries then
			return nil
		end
		local players = 0
		for _, entry in entries do
			players += entry.players
		end
		table.insert(summaries, { activityId = activityId, rooms = #entries, players = players })
	end
	return summaries
end

-- Every public room of every game, busiest first (the Lounge LED wall). nil on error.
function RoomBrowserService.liveRooms(limit: number): { RoomIndex.Entry }?
	local all: { RoomIndex.Entry } = {}
	for activityId in Activities.byId do
		local entries = listRooms(activityId)
		if not entries then
			return nil
		end
		for _, entry in entries do
			table.insert(all, entry)
		end
	end
	table.sort(all, function(a, b)
		if a.players ~= b.players then
			return a.players > b.players
		end
		return a.updatedAt > b.updatedAt
	end)
	while #all > limit do
		table.remove(all)
	end
	return all
end

local function joinListed(player: Player, privateServerId: string): Result
	if game.PrivateServerId ~= "" and privateServerId == game.PrivateServerId then
		return fail("You're already in this room.")
	end
	if RunService:IsStudio() then
		return fail(Teleporter.STUDIO_MESSAGE)
	end
	local record = RoomRecords.get(privateServerId)
	if not record then
		return fail("This room has closed.")
	end
	if record.private then
		return fail("This room is private. Ask the host for the code.")
	end
	local moved, message = Teleporter.toRoom(player, record.accessCode)
	if not moved then
		return fail(message or "Couldn't move you to the room.")
	end
	return { ok = true }
end

function RoomBrowserService.init()
	Teleporter.init()
	NetServer.handle("Room_Games", function(_player: Player)
		local summaries = summarizeGames()
		if not summaries then
			return { ok = false, message = "Couldn't load games right now." }
		end
		return { ok = true, games = summaries }
	end)
	NetServer.handle("Room_List", function(_player: Player, activityId: string)
		local entries = listRooms(activityId)
		if not entries then
			return { ok = false, message = "Couldn't load rooms right now." }
		end
		return { ok = true, rooms = entries, currentRoomId = game.PrivateServerId }
	end)
	NetServer.handle("Room_Join", function(player: Player, privateServerId: string)
		if busy[player] then
			return fail("Still working on your last request.")
		end
		busy[player] = true
		local ok, result = pcall(joinListed, player, privateServerId)
		busy[player] = nil
		if not ok then
			Log.warn("Rooms", `join from {player.Name} errored: {tostring(result)}`)
			return fail("Something went wrong. Please try again.")
		end
		return result
	end)
end

function RoomBrowserService.start()
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return RoomBrowserService
