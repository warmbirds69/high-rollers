--!strict
-- Room-wide state every client can read, kept as attributes on ReplicatedStorage.HR_Room:
--   EnvironmentId (string)   which room this server shows (Config/Environments)
--   ActivityId    (string)   what the room is for (Config/Activities)
--   RoomName      (string)   filtered name chosen by the creator ("" when none)
--   JoinCode      (string)   6-character code to join this room ("" when none)
--   Private       (boolean)  private rooms are only joinable by code
--   PicturesOff   (boolean)  the host turned pictures in the chat off
--   HostUserId    (number)   who is host right now, 0 when there is none
-- MapSwitch adds MovingTo and NextMap. The map, name and privacy can change while the room is open.
-- The folder's presence is also how clients know they are in a room server.
--
-- Where the state comes from:
--   reserved server (created in the Lounge)  its RoomRecord; the creator is host
--   anything else (Studio too)               defaults; the first player to join is host
-- When the host leaves, ModerationService passes the room on. Whoever created the room is
-- host again when they come back.

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Activities = require(ReplicatedStorage.Shared.Config.Activities)
local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local ServerList = require(ReplicatedStorage.Shared.Room.ServerList)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local MapLoader = require(script.Parent.MapLoader)
local RoomRecords = require(script.Parent.Parent.Common.RoomRecords)
local RoomIndex = require(script.Parent.Parent.Common.RoomIndex)
local Teleporter = require(script.Parent.Parent.Common.Teleporter)
local RoomService = require(script.Parent.Parent.Common.RoomService)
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

-- Tells the menu's room list about a change; set while the room runs (startListing).
local relist: () -> () = function() end

-- Saves the changed record, so people who join by code or from the list get the new facts.
local function saveRecord()
	local current = record
	if current then
		task.spawn(RoomRecords.refresh, current)
		relist()
	end
end

-- The new map already stands (MapSwitch).
function RoomStateService.setEnvironment(env: Environments.Environment)
	environment = env
	folder:SetAttribute("EnvironmentId", env.id)
	if record then
		record.environmentId = env.id
		saveRecord()
	end
end

type Result = { ok: boolean, message: string? }

-- Manage server: the host renames the room, or opens or closes it to the room list.
local function edit(player: Player, request: { name: string?, private: boolean?, pictures: boolean? }): Result
	if not RoomStateService.isHost(player) then
		return { ok = false, message = "Only the host can do that." }
	end
	local private = request.private
	if private ~= nil and not record then
		return { ok = false, message = "This room has no code, so it can't be private." }
	end
	if request.name then
		local name, problem = RoomService.checkName(player, request.name)
		if not name then
			return { ok = false, message = problem }
		end
		if not RoomStateService.isHost(player) then -- the check takes a moment
			return { ok = false, message = "Only the host can do that." }
		end
		folder:SetAttribute("RoomName", name)
		if record then
			record.name = name
		end
	end
	if request.pictures ~= nil then
		folder:SetAttribute(PictureRules.OFF_ATTRIBUTE, not request.pictures)
	end
	if private ~= nil and record then
		folder:SetAttribute("Private", private)
		record.private = private
	end
	saveRecord()
	return { ok = true }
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

	NetServer.handle("Room_Edit", edit)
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

-- Public rooms report themselves to the Lounge browser (RoomIndex); a room that turns private
-- is taken off the list.
local function startListing(current: RoomRecords.Record, activityId: string)
	local countryOf: { [Player]: string } = {}
	local function entry(): RoomIndex.Entry
		local host = Players:GetPlayerByUserId(RoomStateService.hostUserId())
		local guests: { number } = {}
		local codes: { string } = {}
		for _, player in Players:GetPlayers() do
			if player ~= host and #guests < ServerList.GUESTS_SHOWN then
				table.insert(guests, player.UserId)
			end
			table.insert(codes, countryOf[player] or "")
		end
		local playing = folder:GetAttribute("Game")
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
			hostDisplayName = if host then host.DisplayName else nil,
			createdAt = current.createdAt,
			game = if type(playing) == "string" then playing else "",
			language = if host then ServerList.languageOf(host.LocaleId) else "",
			guests = guests,
			-- A lone player's country would be the host's, so it waits for company.
			countries = if #codes >= 2 then ServerList.tally(codes) else {},
		}
	end
	local closing = false
	local pending = false
	local listed = false
	local function report()
		if not current.private then
			listed = true
			RoomIndex.publish(entry())
		end
		-- Also when it turned private while that was on its way.
		if current.private and listed then
			listed = false
			RoomIndex.remove(activityId, current.privateServerId)
		end
	end
	local function publishSoon()
		-- Joins and leaves come in bursts; publish once per burst.
		if pending or closing then
			return
		end
		pending = true
		task.delay(2, function()
			pending = false
			if not closing then
				report()
			end
		end)
	end
	relist = publishSoon
	-- Kept only while the player is here, and only ever sent out as totals.
	local function findCountry(player: Player)
		local ok, code = pcall(function()
			return LocalizationService:GetCountryRegionForPlayerAsync(player)
		end)
		if ok and type(code) == "string" and player.Parent == Players then
			countryOf[player] = code
			publishSoon()
		end
	end
	Players.PlayerAdded:Connect(function(player)
		publishSoon()
		findCountry(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(findCountry, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		countryOf[player] = nil
		publishSoon()
	end)
	folder:GetAttributeChangedSignal("Game"):Connect(publishSoon)
	folder:GetAttributeChangedSignal("HostUserId"):Connect(publishSoon)
	task.spawn(function()
		while not closing do
			report()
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
	if current then
		local activityId = folder:GetAttribute("ActivityId")
		startListing(current, if type(activityId) == "string" then activityId else Activities.default)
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
