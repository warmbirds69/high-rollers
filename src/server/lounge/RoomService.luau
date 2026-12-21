--!strict
-- Lounge side of rooms: create a room (a reserved server of the Room place) and join
-- one by its code. Records live in MemoryStore (RoomRecords); the access code never
-- leaves the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local TextService = game:GetService("TextService")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local Limits = require(ReplicatedStorage.Shared.Config.Limits)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Activities = require(ReplicatedStorage.Shared.Config.Activities)
local JoinCode = require(ReplicatedStorage.Shared.Room.JoinCode)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local RoomRecords = require(script.Parent.Parent.Common.RoomRecords)
local RoomIndex = require(script.Parent.Parent.Common.RoomIndex)
local Teleporter = require(script.Parent.Parent.Common.Teleporter)

local RoomService = {}

export type Result = { ok: boolean, message: string? }

local busy: { [Player]: boolean } = {}
local random = Random.new()

local function fail(message: string): Result
	return { ok = false, message = message }
end

local function trim(text: string): string
	return (string.gsub(string.gsub(text, "^%s+", ""), "%s+$", ""))
end

-- Roblox text filter for a name everyone will see. nil = the filter could not run.
local function filterForEveryone(text: string, userId: number): string?
	local ok, result = pcall(function()
		local filtered = TextService:FilterStringAsync(text, userId, Enum.TextFilterContext.PublicChat)
		return filtered:GetNonChatStringForBroadcastAsync()
	end)
	if ok and type(result) == "string" then
		return result
	end
	Log.warn("Rooms", `text filter failed: {tostring(result)}`)
	return nil
end

local function create(player: Player, name: string, private: boolean): Result
	name = trim(name)
	local length = utf8.len(name) or 0
	if length < Limits.Room.NameMinLength then
		return fail(`Room names need at least {Limits.Room.NameMinLength} characters.`)
	end
	local filtered = filterForEveryone(name, player.UserId)
	if filtered == nil then
		return fail("Couldn't check that name right now. Please try again.")
	end
	if filtered ~= name then
		return fail("That name isn't allowed. Please try another one.")
	end

	if RunService:IsStudio() then
		return fail(Teleporter.STUDIO_MESSAGE)
	end

	local ok, accessCode, privateServerId = pcall(function()
		return TeleportService:ReserveServer(Places.RoomPlaceId)
	end)
	if not ok or type(accessCode) ~= "string" or type(privateServerId) ~= "string" then
		Log.warn("Rooms", `ReserveServer failed: {tostring(accessCode)}`)
		return fail("Couldn't open a new room right now. Please try again.")
	end

	local joinCode: string? = nil
	for _ = 1, 5 do
		local candidate = JoinCode.generate(random)
		if RoomRecords.claimCode(candidate, privateServerId) then
			joinCode = candidate
			break
		end
	end
	if not joinCode then
		return fail("Couldn't open a new room right now. Please try again.")
	end

	local record: RoomRecords.Record = {
		privateServerId = privateServerId,
		accessCode = accessCode,
		joinCode = joinCode,
		name = name,
		environmentId = Environments.default,
		activityId = Activities.default,
		private = private,
		hostUserId = player.UserId,
		hostName = player.Name,
		createdAt = os.time(),
	}
	if not RoomRecords.put(record, RoomRecords.CREATE_TTL) then
		return fail("Couldn't save the new room. Please try again.")
	end
	Log.info(
		"Rooms",
		`{player.Name} created "{name}" ({joinCode}, {if private then "private" else "public"})`
	)

	local moved, message = Teleporter.toRoom(player, accessCode)
	if not moved then
		return fail(message or "Couldn't move you to the room.")
	end
	return { ok = true }
end

local function joinByCode(player: Player, text: string): Result
	local code = JoinCode.normalize(text)
	if not code then
		return fail(`Room codes are {JoinCode.Length} letters and numbers.`)
	end
	if RunService:IsStudio() then
		return fail(Teleporter.STUDIO_MESSAGE)
	end
	local privateServerId = RoomRecords.resolveCode(code)
	local record = privateServerId and RoomRecords.get(privateServerId)
	if not record then
		return fail("No open room has that code. It may have closed.")
	end
	local moved, message = Teleporter.toRoom(player, record.accessCode)
	if not moved then
		return fail(message or "Couldn't move you to the room.")
	end
	return { ok = true }
end

-- Room lists are shared by everyone in this Lounge server for a few seconds, so a full
-- Lounge refreshing its browsers costs MemoryStore one read per game, not one per player.
local LIST_CACHE_SECONDS = 5
local listCache: { [string]: { at: number, entries: { RoomIndex.Entry } } } = {}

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

local function joinListed(player: Player, privateServerId: string): Result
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

-- One room request at a time per player.
local function exclusive(player: Player, work: () -> Result): Result
	if busy[player] then
		return fail("Still working on your last request.")
	end
	busy[player] = true
	local ok, result = pcall(work)
	busy[player] = nil
	if not ok then
		Log.warn("Rooms", `request from {player.Name} errored: {tostring(result)}`)
		return fail("Something went wrong. Please try again.")
	end
	return result
end

function RoomService.init()
	Teleporter.init()
	NetServer.handle("Room_Create", function(player: Player, request: { name: string, private: boolean })
		return exclusive(player, function()
			return create(player, request.name, request.private)
		end)
	end)
	NetServer.handle("Room_JoinByCode", function(player: Player, text: string)
		return exclusive(player, function()
			return joinByCode(player, text)
		end)
	end)
	RoomService.initBrowser()
end

function RoomService.initBrowser()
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
		return { ok = true, rooms = entries }
	end)
	NetServer.handle("Room_Join", function(player: Player, privateServerId: string)
		return exclusive(player, function()
			return joinListed(player, privateServerId)
		end)
	end)
end

function RoomService.start()
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return RoomService
