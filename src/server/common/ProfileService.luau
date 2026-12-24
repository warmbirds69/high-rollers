--!strict
-- Saved player profiles (DataStore "HR_Profiles_v1", one key per player).
--
-- Lifecycle per player:
--   join   -> load with a session lock (waits for the previous server during a teleport)
--   every AUTOSAVE_SECONDS -> save and refresh the lock
--   leave  -> final save that releases the lock
--   server shutdown -> final save for everyone still here (BindToClose)
--
-- Status is replicated in the Player attribute HR_DataStatus:
--   "Loading"  still loading
--   "Saved"    loaded; changes are saved
--   "Offline"  the DataStore couldn't be used (Studio without API access, an outage,
--              or data from a newer game version): defaults for this session, NOTHING
--              is written, so no saved progress can be damaged
--   "Lost"     another server took this profile over; this server stops writing
--
-- In Studio the wallet (chips, Credits and what they buy) is a test copy: the real one is
-- saved back unchanged (ProfileSchema.withWallet).
--
-- Other services read and change data only through get / whenLoaded / update.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local SessionLock = require(ReplicatedStorage.Shared.Data.SessionLock)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Log = require(ReplicatedStorage.Shared.Util.Log)

type Profile = ProfileSchema.Profile

export type Status = "Loading" | "Saved" | "Offline" | "Lost"

type Session = {
	player: Player,
	userId: number,
	profile: Profile,
	status: Status,
	loaded: boolean,
	saving: boolean,
	released: boolean,
	clockMark: number, -- os.clock() when play time was last added
	realWallet: ProfileSchema.Wallet?, -- Studio only: what to save instead of the test wallet
}

local STORE_NAME = "HR_Profiles_v1"
local MAX_ERRORS = 3
local SHUTDOWN_LIMIT = 25

-- In Studio JobId is empty; give this test server its own id.
local JOB_ID = if game.JobId ~= "" then game.JobId else HttpService:GenerateGUID(false)

local ProfileService = {}

-- Fires once per player when their profile is ready (saved or offline).
ProfileService.Loaded = Signal.new() :: Signal.Signal<Player, Profile>
-- Fires after a profile is written to the DataStore (userId, the saved profile).
-- Offline profiles never save, so they never fire this.
ProfileService.Saved = Signal.new() :: Signal.Signal<number, Profile>

local sessions: { [Player]: Session } = {}
local store: DataStore? = nil
local storeError: string? = nil

local function keyFor(userId: number): string
	return `u_{userId}`
end

local function setStatus(session: Session, status: Status)
	session.status = status
	if session.player.Parent then
		session.player:SetAttribute("HR_DataStatus", status)
	end
end

local function getStore(): DataStore?
	if store or storeError then
		return store
	end
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		storeError = tostring(result)
		Log.warn("Data", `DataStore unavailable: {storeError}`)
	end
	return store
end

local function isAccessError(message: string): boolean
	return string.find(message, "StudioAccessToApisNotAllowed", 1, true) ~= nil
		or string.find(message, "API Services", 1, true) ~= nil
		or string.find(message, "not allowed", 1, true) ~= nil
end

-- Adds the time since the last mark to the profile's play time.
local function addPlayTime(session: Session)
	local whole = math.max(0, math.floor(os.clock() - session.clockMark))
	session.profile.playSeconds += whole
	session.clockMark += whole
end

---------------------------------------------------------------- load

type LoadResult = { profile: Profile?, offline: boolean }

local function loadFromStore(userId: number, isPresent: () -> boolean): LoadResult
	local dataStore = getStore()
	if not dataStore then
		return { profile = nil, offline = true }
	end
	-- In Studio a lock left by a stopped test server shouldn't hold up the next test long.
	local waited = if RunService:IsStudio() then SessionLock.HANDOFF_WAIT - 4 else 0
	local errors = 0
	while true do
		local decision: string = "error"
		local loaded: Profile? = nil
		local ok, err = pcall(function()
			dataStore:UpdateAsync(keyFor(userId), function(doc: any)
				local current = if type(doc) == "table" then doc else {}
				local now = os.time()
				if SessionLock.decide(current.lock, JOB_ID, now, waited) == "wait" then
					decision = "wait"
					return nil
				end
				local profile, reason = ProfileSchema.migrate(current.profile, now)
				if not profile then
					decision = reason or "newer"
					return nil
				end
				decision = "take"
				loaded = profile
				return { profile = profile, lock = SessionLock.make(JOB_ID, game.PlaceId, now) }, { userId }
			end)
		end)
		if not ok then
			errors += 1
			local message = tostring(err)
			Log.warn("Data", `load {userId} failed ({errors}/{MAX_ERRORS}): {message}`)
			if isAccessError(message) or errors >= MAX_ERRORS then
				return { profile = nil, offline = true }
			end
			task.wait(2 ^ errors)
		elseif decision == "wait" then
			task.wait(SessionLock.RETRY_SECONDS)
			waited += SessionLock.RETRY_SECONDS
		elseif decision == "take" then
			return { profile = loaded, offline = false }
		else
			Log.warn("Data", `profile {userId} was saved by a newer game version; running offline`)
			return { profile = nil, offline = true }
		end
		if not isPresent() then
			return { profile = nil, offline = true }
		end
	end
end

---------------------------------------------------------------- save

-- Writes the profile. release = true clears the lock (player left / shutdown).
local function save(session: Session, release: boolean)
	if session.status ~= "Saved" or session.released then
		return
	end
	-- Only one write at a time per player; a release waits for an autosave to finish.
	while session.saving do
		task.wait(0.1)
	end
	if session.status ~= "Saved" or session.released then
		return
	end
	local dataStore = getStore()
	if not dataStore then
		return
	end
	session.saving = true
	if release then
		session.released = true
	end
	addPlayTime(session)
	session.profile.lastSeenAt = os.time()
	local wallet = session.realWallet
	local function toSave(): Profile
		return if wallet then ProfileSchema.withWallet(session.profile, wallet) else session.profile
	end

	local lost = false
	local errors = 0
	while errors < MAX_ERRORS do
		local ok, err = pcall(function()
			dataStore:UpdateAsync(keyFor(session.userId), function(doc: any)
				local current = if type(doc) == "table" then doc else {}
				if not SessionLock.canSave(current.lock, JOB_ID) then
					lost = true
					return nil
				end
				local lock = if release then nil else SessionLock.make(JOB_ID, game.PlaceId, os.time())
				return { profile = toSave(), lock = lock }, { session.userId }
			end)
		end)
		if ok then
			break
		end
		errors += 1
		Log.warn("Data", `save {session.userId} failed ({errors}/{MAX_ERRORS}): {err}`)
		if errors < MAX_ERRORS then
			task.wait(2 ^ errors)
		end
	end
	session.saving = false
	if errors < MAX_ERRORS and not lost then
		ProfileService.Saved:Fire(session.userId, toSave())
	end
	if lost then
		Log.warn("Data", `profile {session.userId} is owned by another server; this server stops saving it`)
		setStatus(session, "Lost")
	end
end

---------------------------------------------------------------- public API

-- The player's profile, or nil while it is still loading.
function ProfileService.get(player: Player): Profile?
	local session = sessions[player]
	return if session and session.loaded then session.profile else nil
end

function ProfileService.status(player: Player): Status?
	local session = sessions[player]
	return session and session.status
end

-- Yields until the player's profile is ready. nil if they left first.
function ProfileService.whenLoaded(player: Player): Profile?
	while player.Parent do
		local session = sessions[player]
		if session and session.loaded then
			return session.profile
		end
		task.wait(0.2)
	end
	return nil
end

-- Changes the player's profile (it is saved with the next autosave or on leave).
-- Waits for the profile to load. Returns false if the player left first.
function ProfileService.update(player: Player, change: (Profile) -> ()): boolean
	local profile = ProfileService.whenLoaded(player)
	if not profile then
		return false
	end
	change(profile)
	return true
end

-- The player's public numbers with this session's play time included, or nil while
-- the profile is loading.
function ProfileService.stats(player: Player): ProfileSchema.Summary?
	local session = sessions[player]
	if not session or not session.loaded then
		return nil
	end
	addPlayTime(session)
	return ProfileSchema.summary(session.profile)
end

---------------------------------------------------------------- lifecycle

-- Someone who leaves and comes straight back to this same server: their last save has to
-- finish before their profile is read again, or it would be read without it.
local function waitForLastSave(player: Player)
	local function stillSaving(): boolean
		for other, session in sessions do
			if other ~= player and session.userId == player.UserId then
				return true
			end
		end
		return false
	end
	local started = os.clock()
	while stillSaving() and os.clock() - started < SHUTDOWN_LIMIT do
		task.wait(0.1)
	end
end

local function onPlayerAdded(player: Player)
	local session: Session = {
		player = player,
		userId = player.UserId,
		profile = ProfileSchema.new(os.time()),
		status = "Loading",
		loaded = false,
		saving = false,
		released = false,
		clockMark = os.clock(),
	}
	sessions[player] = session
	setStatus(session, "Loading")

	waitForLastSave(player)
	local result = loadFromStore(player.UserId, function()
		return player.Parent ~= nil
	end)
	if result.profile then
		session.profile = result.profile
		session.status = "Saved"
	else
		session.status = "Offline"
	end
	session.clockMark = os.clock()
	if RunService:IsStudio() then
		session.realWallet = ProfileSchema.wallet(session.profile)
	end
	ProfileSchema.onJoin(session.profile, os.time())

	if not player.Parent then
		-- Left while loading: hand the lock straight back.
		if session.status == "Saved" then
			save(session, true)
		end
		return
	end
	session.loaded = true
	setStatus(session, session.status)
	Log.info("Data", `{player.Name}: profile {session.status} (visit {session.profile.visits})`)
	ProfileService.Loaded:Fire(player, session.profile)
end

local function onPlayerRemoving(player: Player)
	local session = sessions[player]
	if not session then
		return
	end
	if session.loaded then
		save(session, true)
	end
	sessions[player] = nil
end

-- Profile card data for a player in this server.
local function profileCard(_requester: Player, userId: number): any
	local target = Players:GetPlayerByUserId(userId)
	local session = target and sessions[target]
	if not session or not session.loaded then
		return { ok = false, message = "Profile isn't available right now." }
	end
	-- Offline data is only this session's defaults: don't present it as their history
	-- (Studio shows it anyway so the card can be tested without API access).
	if session.status ~= "Saved" and not RunService:IsStudio() then
		return { ok = false, message = "This player's stats couldn't be loaded in this server." }
	end
	addPlayTime(session)
	return { ok = true, profile = ProfileSchema.summary(session.profile) }
end

function ProfileService.init()
	NetServer.handle("Profile_Get", profileCard)
end

function ProfileService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while true do
			task.wait(SessionLock.AUTOSAVE_SECONDS)
			for _, session in sessions do
				if session.loaded then
					task.spawn(save, session, false)
				end
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player, session in sessions do
			if session.loaded then
				pending += 1
				task.spawn(function()
					save(session, true)
					pending -= 1
				end)
			end
			sessions[player] = nil
		end
		local started = os.clock()
		while pending > 0 and os.clock() - started < SHUTDOWN_LIMIT do
			task.wait(0.1)
		end
	end)
end

return ProfileService
