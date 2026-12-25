--!strict
-- Starts server services in a fixed order: every service's init() runs before any start().
-- init() wires remotes and internal references; start() begins work (player events, loops).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local Log = require(ReplicatedStorage.Shared.Util.Log)

export type Service = {
	init: (() -> ())?,
	start: (() -> ())?,
}

local Bootstrap = {}

-- Confirms this server runs inside the configured experience and the expected place.
-- Catches a Universe id / Place id mix-up the first time the place is played. Returns false when
-- these are the services of our other place: syncing the wrong project into a place leaves that
-- one's old server folder behind, and it would answer requests with old code.
local function verifyIds(placeName: string): boolean
	if game.PlaceId == 0 then
		Log.warn("Boot", "place is not published yet; skipping id check")
		return true
	end
	if game.GameId ~= Places.UniverseId then
		Log.warn(
			"Boot",
			`universe id mismatch: running in {game.GameId}, Config/Places says {Places.UniverseId}`
		)
	end
	local kind = Places.kindOf(game.PlaceId)
	if kind ~= placeName and kind ~= "Unknown" then
		Log.warn(
			"Boot",
			`not starting the {placeName} services: this is the {kind} place. Delete ServerScriptService.{placeName}.`
		)
		return false
	elseif kind ~= placeName then
		Log.warn(
			"Boot",
			`place id {game.PlaceId} is "{kind}" in Config/Places, but this is the {placeName} build`
		)
	else
		Log.info("Boot", `ids verified: universe {game.GameId}, {placeName} place {game.PlaceId}`)
	end
	return true
end

function Bootstrap.run(placeName: string, services: { [string]: Service }, order: { string })
	if not verifyIds(placeName) then
		return
	end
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
