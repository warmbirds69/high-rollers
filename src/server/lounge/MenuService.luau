--!strict
-- The Lounge place is a menu screen: nobody has a character here, and the Gold Room map
-- is only the picture behind the menu (client Controllers/MenuBackdrop).
-- This service clears out what the old walkable Lounge left in the place file and feeds
-- the menu's live rooms and scrolling strip. Publishes on ReplicatedStorage.HR_Lounge (a Folder):
--   attribute Boards  JSON { [boardId]: { Entry } }   refreshed every BOARD_SECONDS
--   attribute Rooms   JSON { RoomIndex.Entry }        refreshed every ROOM_SECONDS
--   attribute BoardsOk / RoomsOk  false when the last read failed (the menu says so)
-- One read per refresh for the whole server, however many players are watching.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Leaderboards = require(ReplicatedStorage.Shared.Config.Leaderboards)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local LeaderboardService = require(script.Parent.Parent.Common.LeaderboardService)
local RoomBrowserService = require(script.Parent.Parent.Common.RoomBrowserService)

local MenuService = {}

local BOARD_SECONDS = 60
local ROOM_SECONDS = 10
local ROOMS_SHOWN = 20

-- Left in the place file by the walkable Lounge and Roblox's starter place.
local LEFTOVERS = { "Lounge", "SpawnLocation", "Baseplate" }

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

local function noCharacter(player: Player)
	-- The map never streams in around a character that isn't there, so say where to look.
	local map = Workspace:FindFirstChild(Environments.byId[Environments.default].mapName)
	local markers = map and map:FindFirstChild("Markers")
	local centre = markers and markers:FindFirstChild("RoomCamera")
	if centre and centre:IsA("BasePart") then
		player.ReplicationFocus = centre
	end
	if player.Character then
		player.Character:Destroy()
		player.Character = nil
	end
end

function MenuService.init()
	Players.CharacterAutoLoads = false
	for _, name in LEFTOVERS do
		local old = Workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local map = Workspace:FindFirstChild(Environments.byId[Environments.default].mapName)
	if map and map:IsA("Model") then
		map.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	else
		Log.warn("Menu", "the Gold Room map is missing, so the menu has a plain background")
	end
	-- A room's state folder saved into the Lounge file by mistake makes clients think
	-- they are in a room (no menu, locked controls). The Lounge never has one.
	local stale = ReplicatedStorage:FindFirstChild("HR_Room")
	if stale then
		Log.warn("Menu", "removed a stale HR_Room folder saved in this place file")
		stale:Destroy()
	end
	folder = Instance.new("Folder")
	folder.Name = "HR_Lounge"
	folder:SetAttribute("Boards", "{}")
	folder:SetAttribute("Rooms", "[]")
	folder.Parent = ReplicatedStorage
end

function MenuService.start()
	Players.PlayerAdded:Connect(noCharacter)
	for _, player in Players:GetPlayers() do
		noCharacter(player)
	end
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

return MenuService
