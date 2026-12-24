--!strict
-- Which game (if any) is running at the room's table. Only one at a time: a game claims
-- the table when a match starts and releases it at the end. Clients read it from the
-- room folder's Game attribute ("" = the table is free).
--
-- Also counts the House Prizes paid to people playing alone, shared by every game.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)

local TableGame = {}

local SOLO_PRIZES_PER_HOUR = 3

local current: string? = nil
local soloPrizes: { [number]: { number } } = {} -- UserId -> os.time() of each one paid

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

-- True if someone playing alone can still be paid a prize this hour (and counts it).
function TableGame.takeSoloPrize(player: Player): boolean
	local now = os.time()
	local list = soloPrizes[player.UserId] or {}
	for i = #list, 1, -1 do
		if now - list[i] >= 3600 then
			table.remove(list, i)
		end
	end
	soloPrizes[player.UserId] = list
	if #list >= SOLO_PRIZES_PER_HOUR then
		return false
	end
	table.insert(list, now)
	return true
end

return TableGame
