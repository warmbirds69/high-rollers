--!strict
-- Feeds the Lounge LED wall. Publishes on ReplicatedStorage.HR_Lounge (a Folder):
--   attribute Boards  JSON { [boardId]: { Entry } }   refreshed every BOARD_SECONDS
--   attribute Rooms   JSON { RoomIndex.Entry }        refreshed every ROOM_SECONDS
--   attribute BoardsOk / RoomsOk  false when the last read failed (the screen says so)
-- One read per refresh for the whole server, however many players are watching.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Leaderboards = require(ReplicatedStorage.Shared.Config.Leaderboards)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local LeaderboardService = require(script.Parent.Parent.Common.LeaderboardService)
local RoomBrowserService = require(script.Parent.Parent.Common.RoomBrowserService)

local LoungeScreenService = {}

local BOARD_SECONDS = 60
local ROOM_SECONDS = 10
local ROOMS_SHOWN = 8

local folder: Folder

local function refreshBoards()
	local boards = {}
	local anyOk = false
	for _, board in Leaderboards.list do
		local entries = LeaderboardService.top(board)
		if entries then
			anyOk = true
			boards[board.id] = entries
		end
	end
	folder:SetAttribute("BoardsOk", anyOk)
	if anyOk then
		folder:SetAttribute("Boards", HttpService:JSONEncode(boards))
	end
end

local function refreshRooms()
	local rooms = RoomBrowserService.liveRooms(ROOMS_SHOWN)
	folder:SetAttribute("RoomsOk", rooms ~= nil)
	if rooms then
		folder:SetAttribute("Rooms", HttpService:JSONEncode(rooms))
	end
end

function LoungeScreenService.init()
	-- A room's state folder saved into the Lounge file by mistake makes clients think
	-- they are in a room (no screen, locked controls). The Lounge never has one.
	local stale = ReplicatedStorage:FindFirstChild("HR_Room")
	if stale then
		Log.warn("Lounge", "removed a stale HR_Room folder saved in this place file")
		stale:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "HR_Lounge"
	folder:SetAttribute("Boards", "{}")
	folder:SetAttribute("Rooms", "[]")
	folder.Parent = ReplicatedStorage
end

function LoungeScreenService.start()
	task.spawn(function()
		while true do
			pcall(refreshBoards)
			task.wait(BOARD_SECONDS)
		end
	end)
	task.spawn(function()
		while true do
			pcall(refreshRooms)
			task.wait(ROOM_SECONDS)
		end
	end)
end

return LoungeScreenService
