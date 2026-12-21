--!strict
-- Keeps the Lounge leaderboards (Config/Leaderboards) up to date and reads them.
-- Every place writes: when a profile is saved, its ranked numbers are copied into one
-- OrderedDataStore per board (only when they changed). The Lounge reads with top().
-- Offline profiles never save, so they never reach a leaderboard. Studio test players
-- (negative UserIds) are left out.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Leaderboards = require(ReplicatedStorage.Shared.Config.Leaderboards)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ProfileService = require(script.Parent.ProfileService)

local LeaderboardService = {}

export type Entry = { rank: number, userId: number, name: string, value: number }

local stores: { [string]: OrderedDataStore } = {}
-- Last value written this session, per board and user, so unchanged numbers aren't rewritten.
local written: { [string]: { [number]: number } } = {}

local function storeFor(board: Leaderboards.Board): OrderedDataStore?
	local existing = stores[board.id]
	if existing then
		return existing
	end
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(board.store)
	end)
	if not ok then
		return nil
	end
	stores[board.id] = result
	return result
end

local function record(userId: number, profile: any)
	if userId <= 0 then
		return
	end
	for _, board in Leaderboards.list do
		local value = profile[board.field]
		if type(value) ~= "number" then
			continue
		end
		value = math.floor(value)
		local seen = written[board.id]
		if not seen then
			seen = {}
			written[board.id] = seen
		end
		if seen[userId] == value then
			continue
		end
		local store = storeFor(board)
		if not store then
			continue
		end
		local ok, err = pcall(function()
			(store :: OrderedDataStore):SetAsync(tostring(userId), value)
		end)
		if ok then
			seen[userId] = value
		else
			Log.warn("Leaderboard", `{board.id} write for {userId} failed: {err}`)
		end
	end
end

-- Display names for a set of users, one web request for all of them.
local names: { [number]: string } = {}
local function resolveNames(userIds: { number })
	local missing: { number } = {}
	for _, id in userIds do
		if not names[id] then
			table.insert(missing, id)
		end
	end
	if #missing == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(missing)
	end)
	if ok and type(infos) == "table" then
		for _, info in infos do
			names[info.Id] = info.DisplayName
		end
	end
end

-- The board's top entries, best first. nil if the DataStore can't be read right now.
function LeaderboardService.top(board: Leaderboards.Board): { Entry }?
	local store = storeFor(board)
	if not store then
		return nil
	end
	local ok, pages = pcall(function()
		return (store :: OrderedDataStore):GetSortedAsync(false, Leaderboards.SIZE)
	end)
	if not ok then
		Log.warn("Leaderboard", `{board.id} read failed: {pages}`)
		return nil
	end
	local page = (pages :: DataStorePages):GetCurrentPage()
	local ids: { number } = {}
	for _, item in page do
		local id = tonumber(item.key)
		if id and id > 0 then
			table.insert(ids, id)
		end
	end
	resolveNames(ids)
	local entries: { Entry } = {}
	for _, item in page do
		local id = tonumber(item.key)
		if id and id > 0 and type(item.value) == "number" and item.value > 0 then
			table.insert(entries, {
				rank = #entries + 1,
				userId = id,
				name = names[id] or `Player {id}`,
				value = item.value,
			})
		end
	end
	return entries
end

function LeaderboardService.init()
	-- Open every board's store up front (no request is sent until a read or write).
	for _, board in Leaderboards.list do
		storeFor(board)
	end
end

function LeaderboardService.start()
	ProfileService.Saved:Connect(function(userId: number, profile: any)
		-- Copy the numbers now; the write happens off the save path.
		local snapshot = {}
		for _, board in Leaderboards.list do
			snapshot[board.field] = profile[board.field]
		end
		task.spawn(record, userId, snapshot)
	end)
end

return LeaderboardService
