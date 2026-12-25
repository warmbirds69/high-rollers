-- Runs the real BoardService in two pretend servers that share one pretend DataStore.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")
local H = require("./Harness")
local BoardRules = require("../../src/shared/Social/BoardRules")
local Signal = require("../../src/shared/Util/Signal")

local SOURCE = fs.readFile("src/server/common/BoardService.luau")
local ACCESS = fs.readFile("src/server/common/ChatAccess.luau")

-- Shared by every server: the store and the time.
local function newWorld()
	local world = { now = 1_800_000_000, data = {}, down = false }
	local store = {}
	function store:GetAsync(key: string)
		task.wait()
		assert(not world.down, "outage")
		return BoardRules.clean(world.data[key])
	end
	function store:UpdateAsync(key: string, change)
		task.wait()
		assert(not world.down, "outage")
		change(BoardRules.clean(world.data[key])) -- Roblox may run it again with newer data
		local result = change(BoardRules.clean(world.data[key]))
		if result ~= nil then
			world.data[key] = BoardRules.clean(result)
		end
		return result
	end
	world.store = store
	return world
end

local function newServer(world, isStudio: boolean?)
	local joined, leaving = Signal.new(), Signal.new()
	local handlers, here = {}, {}
	local server = {
		handlers = handlers,
		silent = {},
		passes = {},
		noPictures = {},
		credits = {},
		notices = 0,
		announced = {},
		retracted = {},
	}
	local none = function() end
	local services = {
		DataStoreService = {
			GetDataStore = function()
				return world.store
			end,
		},
		Players = {
			PlayerAdded = joined,
			PlayerRemoving = leaving,
			GetPlayers = function()
				local list = {}
				for _, player in here do
					table.insert(list, player)
				end
				return list
			end,
			GetPlayerByUserId = function(_, id)
				return here[id]
			end,
		},
		RunService = {
			IsStudio = function()
				return isStudio == true
			end,
		},
		TextChatService = {
			CanUserChatAsync = function(_, id)
				return not server.silent[id]
			end,
			CanUsersChatAsync = function(_, a, b)
				return not (server.silent[a] or server.silent[b])
			end,
		},
		TextService = {
			FilterStringAsync = function(_, text)
				task.wait()
				return {
					GetNonChatStringForBroadcastAsync = function()
						return (text:gsub("badword", "#######"))
					end,
				}
			end,
		},
		ReplicatedStorage = {
			Shared = {
				Social = { BoardRules = BoardRules },
				Net = {
					Server = {
						handle = function(name, fn)
							handlers[name] = fn
						end,
						fire = function(name, player, data)
							if name == "Board_Announce" then
								server.announced[player.UserId] = data
							else
								server.notices += 1
							end
						end,
						fireAll = function(name, userId, by)
							if name == "Board_Retract" then
								table.insert(server.retracted, { userId = userId, by = by })
							end
						end,
					},
				},
				Util = { Log = { info = none, warn = none } },
			},
		},
	}
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		script = {
			Parent = {
				PictureService = {
					maySee = function(player)
						return not server.noPictures[player.UserId]
					end,
					problem = function(player)
						return if server.passes[player.UserId] then nil else "no pass"
					end,
					check = function(id)
						task.wait()
						return if id == 404 then "not a picture" else nil
					end,
				},
				EconomyService = {
					spendCredits = function(player, amount)
						if server.credits[player] < amount then
							return false
						end
						server.credits[player] -= amount
						return true
					end,
					refundCredits = function(player, amount)
						server.credits[player] += amount
					end,
				},
				ProfileService = {
					get = function(player)
						return { economy = { credits = server.credits[player] } }
					end,
					status = function()
						return "Saved"
					end,
				},
			},
		},
		require = function(module)
			return module
		end,
		task = task,
		Enum = { TextFilterContext = { PublicChat = 1 } },
		os = {
			clock = os.clock,
			time = function()
				return world.now
			end,
		},
	}
	env.script.Parent.ChatAccess = luau.load(luau.compile(ACCESS), { environment = env })()
	local service = luau.load(luau.compile(SOURCE), { environment = env })()
	service.init()
	service.start()
	function server.join(id: number, credits: number)
		local player = { UserId = id, Name = `p{id}`, DisplayName = `P{id}`, Parent = {}, attributes = {} }
		function player:SetAttribute(name, value)
			self.attributes[name] = value
		end
		here[id] = player
		server.credits[player] = credits
		joined:Fire(player)
		task.wait(0.05)
		return player
	end
	return server
end

local function say(server, player, userId: number, badge: string, text: string?, image: number?)
	local request = { userId = userId, badge = badge, text = text or "hello", image = image }
	return server.handlers.Board_Post(player, request)
end

return function()
	H.suite("BoardService", function()
		H.test("a comment costs Credits, gives karma and is there on another server", function()
			local world = newWorld()
			local a = newServer(world)
			local owner, writer = a.join(1, 0), a.join(2, 120)
			H.equal(say(a, writer, 1, "respect").ok, true, "posted")
			H.equal(a.credits[writer], 70, "paid 50")
			H.equal(owner.attributes.HR_Karma, 1, "karma shown")
			H.equal(a.notices, 1, "owner told")
			local b = newServer(world)
			H.equal(b.join(1, 0).attributes.HR_Karma, 1, "karma in the next server")
			H.equal(world.data.u_2.written, 1, "writer total")
			H.equal(world.data.u_2.given, 1, "writer karma given")
		end)

		H.test("one text a minute, also after hopping servers", function()
			local world = newWorld()
			local a, b = newServer(world), newServer(world)
			a.join(1, 0)
			b.join(3, 0)
			H.equal(say(a, a.join(2, 500), 1, "respect").ok, true, "first")
			local hopped = b.join(2, 500)
			local again = say(b, hopped, 3, "respect")
			H.equal(again.ok, false, "too soon")
			H.equal(b.credits[hopped], 500, "not charged")
			H.equal(b.handlers.Board_SetBio(hopped, "hi").ok, false, "a bio counts too")
			H.equal(b.handlers.Board_SetBio(hopped, "").ok, true, "clearing doesn't")
			world.now += 60
			H.equal(say(b, hopped, 3, "respect").ok, true, "a minute later")
		end)

		H.test("comments from two servers at once both count", function()
			local world = newWorld()
			local a, b = newServer(world), newServer(world)
			a.join(1, 0)
			b.join(1, 0)
			local x, y = a.join(2, 500), b.join(3, 500)
			local done = 0
			for _, run in { { a, x }, { b, y } } do
				task.spawn(function()
					say(run[1], run[2], 1, "legend")
					done += 1
				end)
			end
			while done < 2 do
				task.wait()
			end
			H.equal(BoardRules.karma(world.data.u_1), 20, "both")
		end)

		H.test("no charge when it doesn't go through", function()
			local world = newWorld()
			local a = newServer(world)
			a.join(1, 0)
			local writer = a.join(2, 60)
			H.equal(say(a, writer, 1, "respect", "a badword").ok, false, "filtered")
			H.equal(world.data.u_1, nil, "nothing stored")
			world.now += 60
			H.equal(say(a, writer, 1, "legend").ok, false, "can't afford it")
			H.equal(say(a, writer, 2, "respect").ok, false, "own profile")
			H.equal(say(a, writer, 9, "respect").ok, false, "not here")
			H.equal(say(a, writer, 1, "respect", " \n ").ok, false, "empty")
			a.silent[2] = true
			H.equal(say(a, writer, 1, "respect").ok, false, "chat is off for them")
			a.silent[2] = nil
			world.down = true
			H.equal(say(a, writer, 1, "respect").ok, false, "outage")
			H.equal(a.credits[writer], 60, "never charged")
		end)

		H.test("only the owner and the writer can remove", function()
			local world = newWorld()
			local a = newServer(world)
			local owner, writer, other = a.join(1, 0), a.join(2, 500), a.join(3, 0)
			say(a, writer, 1, "notcool")
			local request = { userId = 1, by = 2 }
			H.equal(a.handlers.Board_Remove(other, request).ok, false, "stranger")
			H.equal(a.handlers.Board_Remove(owner, request).ok, true, "owner")
			H.equal(#world.data.u_1.comments, 0, "gone")
			world.now += 60
			H.equal(say(a, writer, 1, "respect").ok, false, "can't come back")
			H.equal(a.credits[writer], 450, "paid once")
		end)

		H.test("words are hidden from players who may not read them", function()
			local world = newWorld()
			local a = newServer(world)
			a.join(1, 0)
			local writer, reader = a.join(2, 500), a.join(3, 0)
			say(a, writer, 1, "respect", "secret")
			local request = { userId = 1, sort = "new", page = 1 }
			H.equal(a.handlers.Board_Comments(reader, request).comments[1].text, "secret", "normally")
			a.silent[3] = true
			local view = a.handlers.Board_Comments(reader, request).comments[1]
			H.equal(view.text, "", "hidden")
			H.equal(view.hidden, true, "marked")
			H.equal(a.handlers.Board_Get(reader, 1).latest.text, "", "newest too")
		end)

		H.test("everyone here hears about a new comment, and it goes when removed", function()
			local world = newWorld()
			local a = newServer(world)
			local owner, writer = a.join(1, 0), a.join(2, 500)
			a.join(3, 0)
			a.join(4, 0)
			a.silent[4] = true
			say(a, writer, 1, "legend", "great host")
			task.wait(0.05)
			for id = 1, 3 do
				H.equal(a.announced[id].text, "great host", `player {id}`)
			end
			H.equal(a.announced[4].text, "", "no words for someone who may not read them")
			H.equal(a.announced[4].badge, "legend", "but the badge")
			H.equal(a.handlers.Board_Remove(owner, { userId = 1, by = 2 }).ok, true, "removed")
			H.equal(#a.retracted, 1, "told")
			a.announced = {}
			H.equal(say(a, writer, 1, "respect").ok, false, "refused")
			H.equal(next(a.announced), nil, "refused comments are not announced")
		end)

		H.test("a picture needs the pass, and shares the minute with words", function()
			local world = newWorld()
			local a = newServer(world)
			a.join(1, 0)
			a.join(5, 0)
			local writer = a.join(2, 500)
			H.equal(say(a, writer, 1, "respect", "look", 77).ok, false, "no pass")
			a.passes[2] = true
			H.equal(say(a, writer, 1, "respect", "look", 404).ok, false, "not a picture")
			H.equal(a.credits[writer], 500, "nothing paid")
			H.equal(say(a, writer, 1, "respect", "", 77).ok, true, "a picture without words, at once")
			H.equal(a.credits[writer], 450, "paid")
			H.equal(say(a, writer, 5, "respect", "", 77).ok, false, "a minute between pictures too")
			H.equal(world.data.u_1.comments[1].image, 77, "stored")
		end)

		H.test("a picture is hidden from players who may not see it", function()
			local world = newWorld()
			local a = newServer(world)
			a.join(1, 0)
			local writer, viewer, silent = a.join(2, 500), a.join(3, 0), a.join(4, 0)
			a.passes[2] = true
			a.noPictures[3] = true
			a.silent[4] = true
			say(a, writer, 1, "respect", "look", 77)
			task.wait(0.05)
			H.equal(a.announced[1].image, 77, "owner sees it in chat")
			H.equal(a.announced[3].image, nil, "not without content sharing")
			H.equal(a.announced[3].text, "", "nor the words")
			H.equal(a.announced[3].badge, "respect", "but the badge")
			world.now += 60
			H.equal(say(a, viewer, 1, "respect").ok, false, "and they can't write one")
			H.equal(a.handlers.Board_SetBio(viewer, "hi").ok, false, "nor a bio")
			H.equal(a.announced[4].image, nil, "nor with chat off")
			local request = { userId = 1, sort = "new", page = 1 }
			local view = a.handlers.Board_Comments(viewer, request).comments[1]
			H.equal(view.image, nil, "hidden on the profile")
			H.equal(view.hidden, true, "and marked")
			H.equal(a.handlers.Board_Comments(silent, request).comments[1].image, nil, "chat off")
			H.equal(a.handlers.Board_Get(writer, 1).latest.image, 77, "the writer sees it")
		end)

		H.test("Studio tests work but save nothing", function()
			local world = newWorld()
			local a = newServer(world, true)
			local owner, writer = a.join(-1, 0), a.join(-2, 500)
			H.equal(say(a, writer, -1, "legend").ok, true, "posted")
			H.equal(owner.attributes.HR_Karma, 10, "karma")
			H.equal(next(world.data), nil, "store untouched")
		end)
	end)
end
