--!strict
-- Starts the table's games from the game picker (Config/Games). Only the host and the
-- mods they chose can pick a game (HostActions.canPickGame), and only while the table is
-- free. Each game's own service runs the match.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Games = require(ReplicatedStorage.Shared.Config.Games)
local HostActions = require(ReplicatedStorage.Shared.Room.HostActions)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local RoomStateService = require(script.Parent.RoomStateService)
local CalledBluffService = require(script.Parent.CalledBluffService)
local StopTheBallService = require(script.Parent.StopTheBallService)
local DealersRunService = require(script.Parent.DealersRunService)
local TableGame = require(script.Parent.TableGame)

local GameService = {}

type Result = { ok: boolean, message: string? }

local STARTERS: { [string]: (Player, number) -> Result } = {
	CalledBluff = CalledBluffService.begin,
	StopTheBall = StopTheBallService.begin,
	DealersRun = DealersRunService.begin,
}

local LEAVERS: { [string]: (Player) -> Result } = {
	CalledBluff = CalledBluffService.leave,
	StopTheBall = StopTheBallService.leave,
	DealersRun = DealersRunService.leave,
}

-- Out of the game but still in their seat. The game goes on while a person is left in it.
-- Also used when the host or a mod unseats someone who is playing.
function GameService.leave(player: Player): Result
	local current = TableGame.current()
	if not current then
		return { ok = false, message = "No game is running." }
	end
	return LEAVERS[current](player)
end

local function start(player: Player, gameId: string, bots: number): Result
	local someoneInCharge = false
	for _, other in Players:GetPlayers() do
		if RoomStateService.isHost(other) or other:GetAttribute("HR_Mod") == true then
			someoneInCharge = true
		end
	end
	local allowed = HostActions.canPickGame(
		RoomStateService.isHost(player),
		player:GetAttribute("HR_Mod") == true,
		someoneInCharge
	)
	if not allowed then
		return { ok = false, message = "Only the host and mods can pick a game." }
	end
	if TableGame.current() then
		return { ok = false, message = "A game is already running at the table." }
	end
	return STARTERS[gameId](player, bots)
end

function GameService.init()
	for _, id in Games.ids do
		assert(STARTERS[id] and LEAVERS[id], `no starter or leaver for game {id}`)
	end
	NetServer.handle("Game_Start", start)
	NetServer.handle("Game_Leave", GameService.leave)
end

return GameService
