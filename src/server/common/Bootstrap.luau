--!strict
-- Starts server services in a fixed order: every service's init() runs before any start().
-- init() wires remotes and internal references; start() begins work (player events, loops).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)

export type Service = {
	init: (() -> ())?,
	start: (() -> ())?,
}

local Bootstrap = {}

function Bootstrap.run(placeName: string, services: { [string]: Service }, order: { string })
	NetServer.init()
	for _, name in order do
		local service = services[name]
		assert(service, `service {name} is listed but missing`)
		if service.init then
			service.init()
		end
	end
	for _, name in order do
		local service = services[name]
		if service.start then
			task.spawn(service.start)
		end
	end
	Log.info("Boot", `{placeName} server started with {#order} services`)
end

return Bootstrap
