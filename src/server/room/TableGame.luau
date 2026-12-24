--!strict
-- Which game (if any) is running at the room's table. Only one at a time: a game claims
-- the table when a match starts and releases it at the end. Clients read it from the
-- room folder's Game attribute ("" = the table is free).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)

local TableGame = {}

local current: string? = nil

local function publish()
	local folder = ReplicatedStorage:FindFirstChild("HR_Room")
	if folder then
		folder:SetAttribute("Game", current or "")
	end
end

function TableGame.current(): string?
	return current
end

-- True when `name` now holds the table.
function TableGame.claim(name: string): boolean
	if current then
		return false
	end
	current = name
	publish()
	return true
end

function TableGame.release(name: string)
	if current == name then
		current = nil
		publish()
	end
end

-- What the AI player that plays on for someone who left is called.
function TableGame.standInName(name: string): string
	return `{name}'s bot`
end

-- Tells everyone else that this player left the game.
function TableGame.announceLeave(player: Player)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			NetServer.fire(
				"Economy_Notice",
				other,
				`{player.DisplayName} left the game. A bot plays on for them.`
			)
		end
	end
end

return TableGame
