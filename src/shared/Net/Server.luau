--!strict
-- Server side of the network layer. Creates the remotes declared in Definitions and
-- wraps every client-to-server handler with argument validation and rate limiting.
-- A request that fails either check is dropped and logged; the handler never runs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Definitions = require(script.Parent.Definitions)
local Validate = require(script.Parent.Parent.Util.Validate)
local RateLimiter = require(script.Parent.Parent.Util.RateLimiter)
local Signal = require(script.Parent.Parent.Util.Signal)
local Log = require(script.Parent.Parent.Util.Log)

local FOLDER_NAME = "HR_Remotes"

local NetServer = {}

-- Fired as (player, remoteName, reason) whenever a request is dropped.
NetServer.Violation = Signal.new() :: Signal.Signal<Player, string, string>

local isStudio = RunService:IsStudio()
local initialized = false
local remotes: { [string]: Instance } = {}
local limiters: { [string]: RateLimiter.RateLimiter } = {}
local violationCounts: { [Player]: number } = {}

local function isEnabled(def: Definitions.Definition): boolean
	return not def.studioOnly or isStudio
end

function NetServer.init()
	assert(RunService:IsServer(), "NetServer.init must run on the server")
	if initialized then
		return
	end
	initialized = true

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	for name, def in Definitions do
		if not isEnabled(def) then
			continue
		end
		local remote: Instance
		if def.kind == "Event" then
			remote = Instance.new("RemoteEvent")
		else
			remote = Instance.new("RemoteFunction")
		end
		remote.Name = name
		remote.Parent = folder
		remotes[name] = remote
		if def.rate then
			limiters[name] = RateLimiter.new(def.rate.capacity, def.rate.refillPerSecond)
		end
	end

	-- Parent last so clients see a complete folder.
	folder.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(function(player)
		for _, limiter in limiters do
			limiter:forget(player)
		end
		violationCounts[player] = nil
	end)
end

local function getRemote(name: string): Instance
	local remote = remotes[name]
	assert(remote, `unknown or disabled remote {name} (did you call NetServer.init?)`)
	return remote
end

local function reportViolation(player: Player, name: string, reason: string)
	local count = (violationCounts[player] or 0) + 1
	violationCounts[player] = count
	-- Log the first few, then every 50th, so a spammer cannot flood the output.
	if count <= 5 or count % 50 == 0 then
		Log.warn("Net", `dropped {name} from {player.Name} ({player.UserId}): {reason} [total {count}]`)
	end
	NetServer.Violation:Fire(player, name, reason)
	local debugRemote = remotes.Debug_Violation
	if isStudio and debugRemote then
		(debugRemote :: RemoteEvent):FireClient(player, name, reason)
	end
end

-- Runs the shared checks. Returns true when the request may proceed.
local function admit(player: Player, name: string, def: Definitions.Definition, ...: unknown): boolean
	local limiter = limiters[name]
	if limiter and not limiter:check(player) then
		reportViolation(player, name, "rate limited")
		return false
	end
	local ok, reason = Validate.args(def.args :: { Validate.Validator }, ...)
	if not ok then
		reportViolation(player, name, reason or "invalid arguments")
		return false
	end
	return true
end

-- Connects a handler to a client-to-server event. Arguments reach the handler
-- only after validation, so the handler may trust their shape (not their intent).
function NetServer.on(name: string, handler: (Player, ...any) -> ())
	local def = Definitions[name]
	assert(def and def.from == "Client" and def.kind == "Event", `{name} is not a client event`)
	local remote = getRemote(name) :: RemoteEvent
	remote.OnServerEvent:Connect(function(player: Player, ...: unknown)
		if admit(player, name, def, ...) then
			handler(player, ...)
		end
	end)
end

-- Handles a client-to-server function. Rejected calls return nil.
function NetServer.handle(name: string, handler: (Player, ...any) -> ...any)
	local def = Definitions[name]
	assert(def and def.from == "Client" and def.kind == "Function", `{name} is not a client function`)
	local remote = getRemote(name) :: RemoteFunction
	remote.OnServerInvoke = function(player: Player, ...: unknown): ...any
		if not admit(player, name, def, ...) then
			return nil
		end
		return handler(player, ...)
	end
end

function NetServer.fire(name: string, player: Player, ...: any)
	local def = Definitions[name]
	assert(def and def.from == "Server" and def.kind == "Event", `{name} is not a server event`)
	local remote = getRemote(name) :: RemoteEvent
	remote:FireClient(player, ...)
end

function NetServer.fireAll(name: string, ...: any)
	local def = Definitions[name]
	assert(def and def.from == "Server" and def.kind == "Event", `{name} is not a server event`)
	local remote = getRemote(name) :: RemoteEvent
	remote:FireAllClients(...)
end

return NetServer
