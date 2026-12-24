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
local TableGame = require(script.Parent.TableGame)

local GameService = {}

type Result = { ok: boolean, message: string? }

local STARTERS: { [string]: (Player, number) -> Result } = {
	CalledBluff = CalledBluffService.begin,
	StopTheBall = StopTheBallService.begin,
}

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
		assert(STARTERS[id], `no starter for game {id}`)
	end
	NetServer.handle("Game_Start", start)
end

return GameService
