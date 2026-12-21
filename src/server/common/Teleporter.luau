--!strict
-- Moves players between the Lounge and rooms, with retries and readable failures.
-- Roblox only allows teleports in the published game, never in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local Log = require(ReplicatedStorage.Shared.Util.Log)

local Teleporter = {}

Teleporter.STUDIO_MESSAGE = "Moving between the Lounge and rooms only works in the published game. "
	.. "Play from the Roblox app to test this."

local FAILED_MESSAGE = "Couldn't move you right now. Please try again."

local initialized = false
local retried: { [Player]: boolean } = {}

local function teleport(player: Player, placeId: number, options: TeleportOptions?): (boolean, string?)
	if RunService:IsStudio() then
		return false, Teleporter.STUDIO_MESSAGE
	end
	for try = 1, 3 do
		local ok, err = pcall(function()
			TeleportService:TeleportAsync(placeId, { player }, options)
		end)
		if ok then
			return true, nil
		end
		Log.warn("Teleport", `attempt {try} for {player.Name} failed: {tostring(err)}`)
		task.wait(try)
	end
	return false, FAILED_MESSAGE
end

function Teleporter.init()
	if initialized then
		return
	end
	initialized = true
	-- Failures after TeleportAsync returned (server full, place shut down...).
	TeleportService.TeleportInitFailed:Connect(
		function(player: Player, result: Enum.TeleportResult, message: string, placeId: number, options: any)
			Log.warn("Teleport", `{player.Name}: {result.Name} {message}`)
			if result ~= Enum.TeleportResult.Failure and result ~= Enum.TeleportResult.Flooded then
				NetServer.fire("Teleport_Failed", player, FAILED_MESSAGE)
				return
			end
			if retried[player] then
				retried[player] = nil
				NetServer.fire("Teleport_Failed", player, FAILED_MESSAGE)
				return
			end
			retried[player] = true
			task.wait(2)
			if player.Parent then
				local ok = pcall(function()
					TeleportService:TeleportAsync(placeId, { player }, options)
				end)
				if not ok then
					retried[player] = nil
					NetServer.fire("Teleport_Failed", player, FAILED_MESSAGE)
				end
			end
		end
	)
end

function Teleporter.toRoom(player: Player, accessCode: string): (boolean, string?)
	local options = Instance.new("TeleportOptions")
	-- A real TeleportOptions property; the type definitions list it under another name.
	local untyped: any = options
	untyped.ReservedServerAccessCode = accessCode
	return teleport(player, Places.RoomPlaceId, options)
end

function Teleporter.toLounge(player: Player): (boolean, string?)
	return teleport(player, Places.LoungePlaceId, nil)
end

return Teleporter
