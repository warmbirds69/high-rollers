-- The real PictureService: Roblox's content sharing policy decides for every way to post.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local task = require("@lune/task")
local H = require("./Harness")
local P = require("../../src/shared/Social/PictureRules")

local SOURCE = fs.readFile("src/server/common/PictureService.luau")

-- policy() answers for the one player here, or errors like an outage.
local function run(policy: () -> any)
	local handlers, searched = {}, 0
	local player = { Name = "p", Parent = {}, attributes = {} }
	function player:SetAttribute(name, value)
		self.attributes[name] = value
	end
	function player:GetAttribute(name)
		return self.attributes[name]
	end
	local none = function() end
	local services = {
		InsertService = {
			GetFreeDecalsAsync = function()
				searched += 1
				return { { Results = { { AssetId = "77" }, { AssetId = "78" } } } }
			end,
		},
		MarketplaceService = {
			GetProductInfoAsync = function()
				return { AssetTypeId = 13 }
			end,
		},
		Players = {
			PlayerAdded = { Connect = none },
			GetPlayers = function()
				return { player }
			end,
		},
		PolicyService = { GetPolicyInfoForPlayerAsync = policy },
		RunService = {
			IsStudio = function()
				return false
			end,
		},
		ReplicatedStorage = {
			Shared = {
				Config = {
					Passes = {
						owns = function()
							return true
						end,
					},
				},
				Social = { PictureRules = P },
				Net = {
					Server = {
						handle = function(name, fn)
							handlers[name] = fn
						end,
					},
				},
				Util = { Log = { info = none, warn = none } },
			},
		},
	}
	local service = luau.load(luau.compile(SOURCE), {
		environment = {
			game = {
				GetService = function(_, name)
					return services[name]
				end,
			},
			require = function(module)
				return module
			end,
			task = { spawn = task.spawn, wait = none },
			Enum = { InfoType = { Asset = 1 } },
			os = os,
		},
	})()
	service.init()
	service.start()
	return {
		problem = service.problem(player),
		check = handlers.Picture_Check(player, 77),
		search = handlers.Picture_Search(player, { words = "cat", page = 1 }),
		searches = function()
			handlers.Picture_Search(player, { words = "CAT", page = 1 })
			return searched
		end,
	}
end

return function()
	H.suite("PictureService", function()
		H.test("allowed by Roblox: checking and searching work", function()
			local result = run(function()
				return { IsContentSharingAllowed = true }
			end)
			H.equal(result.problem, nil, "may post")
			H.equal(result.check.ok, true, "check")
			H.equal(result.search.ids[2], 78, "found")
			H.equal(result.searches(), 1, "the same words are looked up once")
		end)

		H.test("not allowed, no answer or an outage: nothing works, pass or not", function()
			for name, policy in
				{
					refused = function()
						return { IsContentSharingAllowed = false }
					end,
					missing = function()
						return {}
					end,
					outage = function()
						error("outage")
					end,
				}
			do
				local result = run(policy)
				H.expect(result.problem ~= nil, name .. " post")
				H.equal(result.check.ok, false, name .. " check")
				H.equal(result.search.ok, false, name .. " search")
			end
		end)
	end)
end
