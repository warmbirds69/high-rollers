-- Runs the real ProfileService in several pretend servers that share one pretend DataStore,
-- to prove that saved chips survive quick server hops without being lost or doubled.
-- Time runs SPEED times faster than real time.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")
local H = require("./Harness")
local Cosmetics = require("../../src/shared/Config/Cosmetics")
local ProfileSchema = require("../../src/shared/Data/ProfileSchema")
local SessionLock = require("../../src/shared/Data/SessionLock")
local Signal = require("../../src/shared/Util/Signal")

local SPEED = 200
local SOURCE = fs.readFile("src/server/common/ProfileService.luau")

local realClock = os.clock
local function clock(): number
	return realClock() * SPEED
end
local function wait(seconds: number)
	task.wait(seconds / SPEED)
end

local function copy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local result = {}
	for k, v in value do
		result[k] = copy(v)
	end
	return result
end

-- One DataStore for every server. `delay` = seconds each request takes.
local function newStore()
	local store = { data = {}, delay = 0.2, writes = 0 }
	function store:UpdateAsync(key: string, change)
		wait(store.delay)
		local result = change(copy(store.data[key]))
		if result ~= nil then
			store.data[key] = copy(result)
			store.writes += 1
		end
		return result
	end
	return store
end

local function newServer(jobId: string, store, isStudio: boolean?)
	local joined, leaving = Signal.new(), Signal.new()
	local closers = {}
	local services = {
		DataStoreService = {
			GetDataStore = function()
				return store
			end,
		},
		HttpService = {
			GenerateGUID = function()
				return jobId
			end,
		},
		Players = {
			PlayerAdded = joined,
			PlayerRemoving = leaving,
			GetPlayers = function()
				return {}
			end,
		},
		RunService = {
			IsStudio = function()
				return isStudio == true
			end,
		},
		ReplicatedStorage = {
			Shared = {
				Data = { ProfileSchema = ProfileSchema, SessionLock = SessionLock },
				Net = { Server = { handle = function() end } },
				Util = { Signal = Signal, Log = { info = function() end, warn = function() end } },
			},
		},
	}
	local env = {
		game = {
			JobId = jobId,
			PlaceId = 1,
			GetService = function(_, name)
				return services[name]
			end,
			BindToClose = function(_, fn)
				table.insert(closers, fn)
			end,
		},
		require = function(module)
			return module
		end,
		task = { wait = wait, spawn = task.spawn, delay = task.delay },
		os = {
			clock = clock,
			time = function()
				return 1_000_000 + math.floor(clock())
			end,
		},
	}
	local service = luau.load(luau.compile(SOURCE), { environment = env })()
	service.init()
	service.start()
	local server = { service = service }
	function server.join(userId: number)
		local player = { UserId = userId, Name = `p{userId}`, Parent = {} }
		function player:SetAttribute() end
		task.spawn(function()
			joined:Fire(player)
		end)
		return player
	end
	function server.leave(player)
		-- Roblox keeps Parent set while PlayerRemoving handlers start.
		task.spawn(function()
			leaving:Fire(player)
		end)
		player.Parent = nil
	end
	return server
end

return function()
	H.suite("ProfileService", function()
		H.test("chips follow a player through quick hops, never lost or doubled", function()
			local store = newStore()
			store.delay = 3 -- slow saves: every hop reaches the new server first
			local servers = { newServer("A", store), newServer("B", store), newServer("C", store) }
			local expected = ProfileSchema.START_CHIPS
			for hop = 1, 6 do
				local server = servers[(hop - 1) % 3 + 1]
				local player = server.join(7)
				local profile = server.service.whenLoaded(player)
				H.equal(server.service.status(player), "Saved", `hop {hop} status`)
				H.equal(profile.chips, expected, `hop {hop} chips`)
				profile.chips += 100
				expected += 100
				if hop == 4 then
					profile.chips -= 250 -- a purchase
					table.insert(profile.keepsakes.owned, "seat_velvet")
					expected -= 250
				end
				server.leave(player)
			end
			wait(10)
			H.equal(store.data.u_7.profile.chips, expected, "final save")
			H.equal(#store.data.u_7.profile.keepsakes.owned, 1, "the purchase came along")
			H.equal(store.data.u_7.lock, nil, "lock released")
		end)

		H.test("leaving and coming straight back to the same server keeps the chips", function()
			local store = newStore()
			local server = newServer("A", store)
			local first = server.join(7)
			server.service.whenLoaded(first).chips += 500
			store.delay = 6 -- the last save is slow...
			server.leave(first)
			store.delay = 0.5 -- ...and the next load would overtake it
			local second = server.join(7)
			local profile = server.service.whenLoaded(second)
			H.equal(profile.chips, ProfileSchema.START_CHIPS + 500, "chips are there")
			profile.chips += 1
			server.leave(second)
			wait(10)
			H.equal(store.data.u_7.profile.chips, ProfileSchema.START_CHIPS + 501, "and still save")
		end)

		H.test(
			"a frame refund is saved once across servers, and a Studio test leaves it for later",
			function()
				local store = newStore()
				local old = ProfileSchema.new(1)
				old.economy.credits = 75
				old.clubItems = { "frame_rosegold", "border_ice" }
				store.data.u_7 = { profile = old }
				local function visit(server)
					server.service.Loaded:Connect(function(_, profile)
						profile.economy.credits += Cosmetics.takeRefunded(profile.clubItems) -- as EconomyService does
					end)
					local player = server.join(7)
					server.service.whenLoaded(player)
					wait(1)
					server.leave(player)
					wait(5)
					return store.data.u_7.profile
				end
				local studio = visit(newServer("studio", store, true))
				H.equal(studio.economy.credits, 75, "Studio pays nothing")
				H.equal(#studio.clubItems, 2, "Studio takes nothing")
				for _, id in { "A", "B" } do
					local saved = visit(newServer(id, store))
					H.equal(saved.economy.credits, 675, `server {id} Credits`)
					H.equal(table.concat(saved.clubItems, ","), "border_ice", `server {id} items`)
				end
			end
		)

		H.test("Studio test chips and what they buy are never saved", function()
			local store = newStore()
			local real = ProfileSchema.new(1)
			real.chips = 340
			real.economy.credits = 75
			real.playSeconds = 10
			store.data.u_7 = { profile = real }
			local server = newServer("studio", store, true)
			local player = server.join(7)
			local saved
			server.service.Saved:Connect(function(_, profile)
				saved = profile
			end)
			local profile = server.service.whenLoaded(player)
			profile.chips = 50000
			profile.chipsEarned += 700
			profile.economy.credits = 50000
			table.insert(profile.keepsakes.owned, "seat_royal")
			table.insert(profile.clubItems, "border_prism")
			profile.settings.potatoMode = true
			wait(5)
			server.leave(player)
			wait(5)
			local after = store.data.u_7.profile
			H.equal(after.chips, 340, "real chips")
			H.equal(after.chipsEarned, 0, "all-time chips")
			H.equal(saved.chipsEarned, 0, "leaderboard sees the real number")
			H.equal(after.economy.credits, 75, "real Credits")
			H.equal(#after.keepsakes.owned, 0, "no items")
			H.equal(#after.clubItems, 0, "no Credits items")
			H.equal(after.settings.potatoMode, true, "settings still save")
			H.equal(after.playSeconds > 10, true, "play time still saves")
		end)
	end)
end
