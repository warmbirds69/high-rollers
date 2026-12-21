--!strict
-- Room-wide state every client can read, kept as attributes on ReplicatedStorage.HR_Room:
--   EnvironmentId (string)   which room this server shows (Config/Environments)
--   ActivityId    (string)   what the room is for (Config/Activities)
--   RoomName      (string)   filtered name chosen by the creator ("" when none)
--   JoinCode      (string)   6-character code to join this room ("" when none)
--   Private       (boolean)  private rooms are only joinable by code
--   HostUserId    (number)   the room's host, 0 when there is none
-- The folder's presence is also how clients know they are in a room server.
--
-- Where the state comes from:
--   reserved server (created in the Lounge)  its RoomRecord; the creator is host
--   Studio                                   defaults; the first player to join is host
--   anything else                            defaults; no host, the host seat stays locked

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Activities = require(ReplicatedStorage.Shared.Config.Activities)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local RoomRecords = require(script.Parent.Parent.Common.RoomRecords)
local Teleporter = require(script.Parent.Parent.Common.Teleporter)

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
	if not record and RunService:IsStudio() and RoomStateService.hostUserId() == 0 then
		folder:SetAttribute("HostUserId", player.UserId)
		Log.info("Room", `Studio: {player.Name} is the host for this test`)
	end
end

function RoomStateService.start()
	local current = record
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
	Players.PlayerRemoving:Connect(function(player)
		-- The host keeps the host seat reserved and can come back with the room code.
		if RoomStateService.isHost(player) then
			Log.info("Room", "host left")
		end
	end)
end

return RoomStateService
