--!strict
-- Room-wide state every client can read, kept as attributes on ReplicatedStorage.HR_Room:
--   EnvironmentId (string)  which room this server shows (Config/Environments)
--   HostUserId    (number)  the room's host, 0 when there is none
-- The folder's presence is also how clients know they are in a room server.
--
-- Host, until Milestone 3 gives rooms an owner:
--   Studio      the first player to join is host (so host seating can be tested)
--   live server no host; the host seat stays locked

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Log = require(ReplicatedStorage.Shared.Util.Log)

local RoomStateService = {}

local folder: Folder

function RoomStateService.environment(): Environments.Environment
	return Environments.byId[Environments.default]
end

function RoomStateService.hostUserId(): number
	local id = folder:GetAttribute("HostUserId")
	return if type(id) == "number" then id else 0
end

function RoomStateService.isHost(player: Player): boolean
	local host = RoomStateService.hostUserId()
	return host ~= 0 and player.UserId == host
end

function RoomStateService.init()
	folder = Instance.new("Folder")
	folder.Name = "HR_Room"
	folder:SetAttribute("EnvironmentId", RoomStateService.environment().id)
	folder:SetAttribute("HostUserId", 0)
	folder.Parent = ReplicatedStorage
end

-- Called by SeatService before it seats a joining player, so the host is known first.
function RoomStateService.onJoin(player: Player)
	if RunService:IsStudio() and RoomStateService.hostUserId() == 0 then
		folder:SetAttribute("HostUserId", player.UserId)
		Log.info("Room", `Studio: {player.Name} is the host for this test`)
	end
end

function RoomStateService.start()
	Players.PlayerRemoving:Connect(function(player)
		-- The host leaving leaves the room without a host; the seat stays reserved
		-- for them until Milestone 3 decides host hand-over.
		if RoomStateService.isHost(player) then
			Log.info("Room", "host left")
		end
	end)
end

return RoomStateService
