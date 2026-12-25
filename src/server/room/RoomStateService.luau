--!strict
-- Room-wide state every client can read, kept as attributes on ReplicatedStorage.HR_Room:
--   EnvironmentId (string)   which room this server shows (Config/Environments)
--   ActivityId    (string)   what the room is for (Config/Activities)
--   RoomName      (string)   filtered name chosen by the creator ("" when none)
--   JoinCode      (string)   6-character code to join this room ("" when none)
--   Private       (boolean)  private rooms are only joinable by code
--   HostUserId    (number)   who is host right now, 0 when there is none
-- The folder's presence is also how clients know they are in a room server.
--
-- Where the state comes from:
--   reserved server (created in the Lounge)  its RoomRecord; the creator is host
--   anything else (Studio too)               defaults; the first player to join is host
-- When the host leaves, ModerationService passes the room on. Whoever created the room is
-- host again when they come back.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Activities = require(ReplicatedStorage.Shared.Config.Activities)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local MapLoader = require(script.Parent.MapLoader)
local RoomRecords = require(script.Parent.Parent.Common.RoomRecords)
local RoomIndex = require(script.Parent.Parent.Common.RoomIndex)
local Teleporter = require(script.Parent.Parent.Common.Teleporter)
local ProfileService = require(script.Parent.Parent.Common.ProfileService)
local EconomyService = require(script.Parent.Parent.Common.EconomyService)

local RoomStateService = {}

local folder: Folder
local record: RoomRecords.Record? = nil
local environment: Environments.Environment = Environments.byId[Environments.default]

function RoomStateService.environment(): Environments.Environment
	return environment
end

function RoomStateService.hostUserId(): number
	local id = folder:GetAttribute("HostUserId")
	return if type(id) == "number" then id else 0
end

function RoomStateService.isHost(player: Player): boolean
	local host = RoomStateService.hostUserId()
	return host ~= 0 and player.UserId == host
end

-- The host, or one of the mods (Player attribute HR_Mod, set by ModerationService).
function RoomStateService.isStaff(player: Player): boolean
	return RoomStateService.isHost(player) or player:GetAttribute("HR_Mod") == true
end

function RoomStateService.setHost(userId: number)
	folder:SetAttribute("HostUserId", userId)
end

local function loadRecord(): RoomRecords.Record?
	if game.PrivateServerId == "" or game.PrivateServerOwnerId ~= 0 then
		return nil -- not a reserved server
	end
	local found = RoomRecords.get(game.PrivateServerId)
	if not found then
		Log.warn("Room", "reserved server has no room record; running without a host")
	end
	return found
end

function RoomStateService.init()
	Teleporter.init()
	record = loadRecord()

	folder = Instance.new("Folder")
	folder.Name = "HR_Room"
	local activityId = Activities.default
	if record then
		environment = Environments.byId[record.environmentId] or environment
		activityId = if Activities.byId[record.activityId] then record.activityId else activityId
		folder:SetAttribute("RoomName", record.name)
		folder:SetAttribute("JoinCode", record.joinCode)
		folder:SetAttribute("Private", record.private)
		folder:SetAttribute("HostUserId", record.hostUserId)
		Log.info("Room", `"{record.name}" ({record.joinCode}), host {record.hostName}`)
	else
		folder:SetAttribute("RoomName", "")
		folder:SetAttribute("JoinCode", "")
		folder:SetAttribute("Private", false)
		folder:SetAttribute("HostUserId", 0)
	end
	MapLoader.load(environment) -- before SeatService reads the map
	folder:SetAttribute("EnvironmentId", environment.id)
	folder:SetAttribute("ActivityId", activityId)
	folder.Parent = ReplicatedStorage

	NetServer.on("Room_Leave", function(player: Player)
		local ok, message = Teleporter.toLounge(player)
		if not ok then
			NetServer.fire("Teleport_Failed", player, message)
		end
	end)
end

-- Called by SeatService before it seats a joining player, so the host is known first.
function RoomStateService.onJoin(player: Player)
	if record then
		if record.hostUserId == player.UserId and not RoomStateService.isHost(player) then
			local standIn = Players:GetPlayerByUserId(RoomStateService.hostUserId())
			RoomStateService.setHost(player.UserId)
			if standIn then
				NetServer.fire(
					"Moderation_Notice",
					standIn,
					`{player.DisplayName} is back, so they're the host again.`,
					"host"
				)
			end
		end
	elseif RoomStateService.hostUserId() == 0 then
		RoomStateService.setHost(player.UserId)
		Log.info("Room", `no room record: {player.Name} is the host`)
	end
end

-- Public rooms report themselves to the Lounge browser (RoomIndex).
local function startListing(current: RoomRecords.Record, activityId: string)
	local function entry(): RoomIndex.Entry
		local host = Players:GetPlayerByUserId(RoomStateService.hostUserId())
		return {
			id = current.privateServerId,
			name = current.name,
			environmentId = environment.id,
			activityId = activityId,
			hostUserId = if host then host.UserId else current.hostUserId,
			hostName = if host then host.Name else current.hostName,
			players = #Players:GetPlayers(),
			maxPlayers = Players.MaxPlayers,
			updatedAt = os.time(),
		}
	end
	local closing = false
	local pending = false
	local function publishSoon()
		-- Joins and leaves come in bursts; publish once per burst.
		if pending or closing then
			return
		end
		pending = true
		task.delay(2, function()
			pending = false
			if not closing then
				RoomIndex.publish(entry())
			end
		end)
	end
	Players.PlayerAdded:Connect(publishSoon)
	Players.PlayerRemoving:Connect(publishSoon)
	task.spawn(function()
		while not closing do
			RoomIndex.publish(entry())
			task.wait(RoomIndex.HEARTBEAT)
		end
	end)
	game:BindToClose(function()
		closing = true
		RoomIndex.remove(activityId, current.privateServerId)
	end)
end

function RoomStateService.start()
	-- Every arrival in a room counts towards the player's "rooms visited".
	ProfileService.Loaded:Connect(function(player, profile)
		profile.roomsVisited += 1
		-- Daily first-room-visit Credits (EconomyService runs after Loaded handlers above it).
		task.defer(EconomyService.roomVisit, player)
	end)

	local current = record
	if current and not current.private then
		local activityId = folder:GetAttribute("ActivityId")
		startListing(current, if type(activityId) == "string" then activityId else Activities.default)
	end
	if current then
		-- Keep the record alive while the room runs; remove it when the server closes.
		task.spawn(function()
			while true do
				task.wait(RoomRecords.REFRESH_EVERY)
				RoomRecords.refresh(current)
			end
		end)
		RoomRecords.refresh(current)
		game:BindToClose(function()
			RoomRecords.remove(current)
		end)
	end
end

return RoomStateService
