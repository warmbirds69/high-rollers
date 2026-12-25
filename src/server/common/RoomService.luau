--!strict
-- Creating a room (a reserved server of the Room place) and joining one by its code, from
-- the menu or from inside another room. Records live in MemoryStore (RoomRecords); the access code never
-- leaves the server.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local TextService = game:GetService("TextService")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local Limits = require(ReplicatedStorage.Shared.Config.Limits)
local Activities = require(ReplicatedStorage.Shared.Config.Activities)
local JoinCode = require(ReplicatedStorage.Shared.Room.JoinCode)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local RoomRecords = require(script.Parent.RoomRecords)
local Teleporter = require(script.Parent.Teleporter)
local ProfileService = require(script.Parent.ProfileService)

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

-- A room name `player` typed: the name to use, or nil and why it can't be used.
function RoomService.checkName(player: Player, name: string): (string?, string?)
	name = trim(name)
	local length = utf8.len(name) or 0
	if length < Limits.Room.NameMinLength then
		return nil, `Room names need at least {Limits.Room.NameMinLength} characters.`
	end
	local filtered = filterForEveryone(name, player.UserId)
	if filtered == nil then
		return nil, "Couldn't check that name right now. Please try again."
	end
	if filtered ~= name then
		return nil, "That name isn't allowed. Please try another one."
	end
	return name, nil
end

type Request = { name: string, private: boolean, environmentId: string }

local function create(player: Player, request: Request): Result
	local name, problem = RoomService.checkName(player, request.name)
	if not name then
		return fail(problem :: string)
	end
	local private = request.private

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
		environmentId = request.environmentId,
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

	ProfileService.update(player, function(profile)
		profile.roomsCreated += 1
	end)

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
	NetServer.handle("Room_Create", function(player: Player, request: Request)
		return exclusive(player, function()
			return create(player, request)
		end)
	end)
	NetServer.handle("Room_JoinByCode", function(player: Player, text: string)
		return exclusive(player, function()
			return joinByCode(player, text)
		end)
	end)
end

function RoomService.start()
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return RoomService
