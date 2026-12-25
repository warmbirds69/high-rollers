-- PictureRules, and the real ChatPictures in a pretend room.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")
local H = require("./Harness")
local P = require("../../src/shared/Social/PictureRules")
local Signal = require("../../src/shared/Util/Signal")

local SOURCE = fs.readFile("src/server/room/ChatPictures.luau")

local function newRoom()
	local handlers, here, attributes = {}, {}, {}
	local room = {
		handlers = handlers,
		now = 1000,
		shown = {},
		gone = {},
		host = 1,
		cannotRead = {},
		room = attributes,
	}
	local none = function() end
	local services = {
		Players = {
			PlayerRemoving = Signal.new(),
			GetPlayers = function()
				return here
			end,
		},
		ReplicatedStorage = {
			FindFirstChild = function()
				return {
					GetAttribute = function(_, name)
						return attributes[name]
					end,
				}
			end,
			Shared = {
				Social = { PictureRules = P },
				Net = {
					Server = {
						handle = function(name, fn)
							handlers[name] = fn
						end,
						fire = function(_, player, data)
							room.shown[player.UserId] = data
						end,
						fireAll = function(_, number)
							table.insert(room.gone, number)
						end,
					},
				},
				Util = { Log = { info = none, warn = print } },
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
				RoomStateService = {
					hostUserId = function()
						return room.host
					end,
				},
				Parent = {
					Common = {
						ChatAccess = {
							mayChat = function()
								return true
							end,
							mayRead = function(viewer)
								return not room.cannotRead[viewer.UserId]
							end,
						},
						PictureService = {
							maySee = function(player)
								return player.attributes.sees ~= false
							end,
							problem = function(player)
								return if player.attributes.pass then nil else "no pass"
							end,
							check = function(id)
								task.wait()
								return if id == 404 then "not a picture" else nil
							end,
						},
					},
				},
			},
		},
		require = function(module)
			return module
		end,
		task = task,
		os = {
			clock = function()
				return room.now
			end,
		},
	}
	local service = luau.load(luau.compile(SOURCE), { environment = env })()
	service.init()
	service.start()
	function room.join(id: number, attrs)
		local player =
			{ UserId = id, Name = `p{id}`, DisplayName = `P{id}`, Parent = {}, attributes = attrs or {} }
		function player:GetAttribute(name)
			return self.attributes[name]
		end
		table.insert(here, player)
		return player
	end
	return room
end

return function()
	H.suite("Pictures", function()
		H.test("reads ids and Roblox links", function()
			H.equal(P.parse("  112902315 "), 112902315, "plain")
			H.equal(P.parse("rbxassetid://112902315"), 112902315, "content")
			H.equal(P.parse("https://create.roblox.com/store/asset/112902315/Cat-2"), 112902315, "store")
			H.equal(P.parse("https://www.roblox.com/library/112902315/Cat"), 112902315, "library")
			H.equal(P.parse("http://www.roblox.com/asset/?id=112902315"), 112902315, "query")
			for _, bad in
				{ "", "0", "cat", "12 cats", "https://example.com/112902315", "99999999999999999999" }
			do
				H.equal(P.parse(bad), nil, bad)
			end
			H.equal(P.thumb(103158222133298), "rbxthumb://type=Asset&id=103158222133298&w=420&h=420", "thumb")
		end)

		H.test("tells words from links and ids", function()
			local function kind(text: string): string?
				local query = P.read(text)
				return query and query.kind
			end
			H.equal(kind("112902315"), "id", "id")
			H.equal(kind("https://www.roblox.com/library/112902315/Cat"), "id", "link")
			H.equal(kind("https://www.roblox.com/home"), "badLink", "no picture in it")
			H.equal(kind("67"), "words", "a short number")
			H.equal(kind(" c "), nil, "one letter")
			H.equal(P.read("  funny   cat ").words, "funny cat", "tidied")
			H.equal(utf8.len(P.read(string.rep("é", 80)).words), P.MAX_SEARCH, "cut")
		end)

		H.test("only images and decals", function()
			H.equal(P.isPictureType(1) and P.isPictureType(13), true, "both")
			H.equal(P.isPictureType(11) or P.isPictureType(nil), false, "a shirt")
		end)

		H.test("everyone who may see it gets it, once a minute", function()
			local room = newRoom()
			local poster = room.join(2, { pass = true })
			room.join(3)
			room.join(4, { sees = false })
			room.join(5)
			room.cannotRead[5] = true
			H.equal(room.handlers.Picture_Send(poster, 404).ok, false, "not a picture")
			H.equal(room.handlers.Picture_Send(poster, 77).ok, true, "sent, a wrong id costs no minute")
			H.equal(room.shown[2].image, 77, "poster")
			H.equal(room.shown[3].image, 77, "viewer")
			H.equal(room.shown[4], nil, "no content sharing")
			H.equal(room.shown[5], nil, "may not read them")
			room.now += 59
			local again = room.handlers.Picture_Send(poster, 77)
			H.equal(again.ok, false, "too soon")
			H.equal(again.wait, 1, "wait")
			room.now += 1
			H.equal(room.handlers.Picture_Send(poster, 77).ok, true, "a minute later")
		end)

		H.test("two at once count as one", function()
			local room = newRoom()
			local poster = room.join(2, { pass = true })
			local sent = 0
			for _ = 1, 2 do
				task.spawn(function()
					if room.handlers.Picture_Send(poster, 77).ok then
						sent += 1
					end
				end)
			end
			task.wait(0.05)
			H.equal(sent, 1, "sent")
		end)

		H.test("no pass, muted or turned off means no picture", function()
			local room = newRoom()
			H.equal(room.handlers.Picture_Send(room.join(2), 77).ok, false, "no pass")
			local muted = room.join(3, { pass = true, HR_ChatMuted = true })
			H.equal(room.handlers.Picture_Send(muted, 77).ok, false, "muted")
			room.room.PicturesOff = true
			H.equal(room.handlers.Picture_Send(room.join(4, { pass = true }), 77).ok, false, "off")
			H.equal(next(room.shown), nil, "nothing shown")
		end)

		H.test("the poster, the host and mods can remove", function()
			local room = newRoom()
			local host = room.join(1, { pass = true })
			local poster = room.join(2, { pass = true })
			local mod, other = room.join(3, { HR_Mod = true }), room.join(4)
			room.handlers.Picture_Send(poster, 77)
			H.equal(room.handlers.Picture_Remove(other, 1).ok, false, "someone else")
			H.equal(room.handlers.Picture_Remove(mod, 1).ok, true, "mod")
			H.equal(room.gone[1], 1, "everyone told")
			H.equal(room.handlers.Picture_Remove(host, 1).ok, false, "already gone")
			room.handlers.Picture_Send(host, 77, "picture:1")
			H.equal(room.shown[1].reply, "picture:1", "says what it replies to")
			H.equal(room.handlers.Picture_Remove(mod, 2).ok, false, "a mod can't remove the host's")
			H.equal(room.handlers.Picture_Remove(host, 2).ok, true, "their own")
		end)
	end)
end
