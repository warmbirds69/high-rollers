--!strict
-- Who plays in a match at the table, for games where every seat plays the whole match
-- (all of them so far): people first, then AI players in as many of the free seats as
-- whoever picked the game asked for. Sitting down at an AI player's seat takes over its score,
-- and an AI player takes over when someone leaves theirs or presses Leave game. Also hands out
-- the House Prize, which is put up by the house; nobody pays in.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Games = require(ReplicatedStorage.Shared.Config.Games)
local TableFill = require(ReplicatedStorage.Shared.Room.TableFill)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local EconomyService = require(script.Parent.Parent.Common.EconomyService)
local SeatService = require(script.Parent.SeatService)
local ChipService = require(script.Parent.ChipService)
local TableBots = require(script.Parent.TableBots)
local TableGame = require(script.Parent.TableGame)

local TablePlayers = {}

local BOT_NAMES = { "Ace", "Velvet", "Diesel", "Pearl", "Smoke", "Ruby", "Onyx", "Domino", "Lux" }
local BOT_NERVE = { 0.7, 1.5 } -- each AI player's own, careful to daring
local AWAY_AFTER = 2 -- picks missed in a row before the table stops waiting for someone
local AWAY_WAIT = 3 -- seconds it still gives them

export type Entry = {
	id: number,
	name: string,
	bot: boolean,
	seat: number,
	nerve: number,
	picks: number, -- made by the person in this seat
	missed: number, -- in a row
}
export type Left = { [number]: boolean } -- UserIds of people who don't play on

local rng = Random.new()

-- Everyone at the table and up to `bots` AI players, in seat order, and how many are people.
-- `out`: people at the table who don't play. Without a list, the text says why the game can't start.
function TablePlayers.lineUp(gameId: string, bots: number, out: Left?): ({ Entry }?, number, string?)
	local entry = Games.byId[gameId]
	local list: { Entry } = {}
	local free = {}
	for seat = 1, SeatService.tableSeatCount() do
		local userId = SeatService.tableOccupant(seat)
		local person = if userId ~= 0 then Players:GetPlayerByUserId(userId) else nil
		if person and not (out and out[userId]) and #list < entry.max then
			table.insert(list, {
				id = person.UserId,
				name = person.DisplayName,
				bot = false,
				seat = seat,
				nerve = 1,
				picks = 0,
				missed = 0,
			})
		elseif userId == 0 then
			table.insert(free, seat)
		end
	end
	local humans = #list
	local limits = { seats = SeatService.tableSeatCount(), min = entry.min, max = entry.max }
	local problem = TableFill.problem(entry.name, humans, bots, limits)
	if problem then
		return nil, humans, problem
	end
	for _, seat in TableFill.seats(free, TableFill.bots(humans, bots, limits), SeatService.hostSeat()) do
		table.insert(list, {
			id = -100 - seat,
			name = BOT_NAMES[(#list % #BOT_NAMES) + 1],
			bot = true,
			seat = seat,
			nerve = rng:NextNumber(BOT_NERVE[1], BOT_NERVE[2]),
			picks = 0,
			missed = 0,
		})
	end
	table.sort(list, function(a, b)
		return a.seat < b.seat
	end)
	return list, humans, nil
end

-- Puts a robot in the seat of every AI player; an empty list clears them all.
function TablePlayers.showBots(list: { Entry })
	local bots = {}
	for _, p in list do
		if p.bot then
			table.insert(bots, { seat = p.seat, name = p.name })
		end
	end
	TableBots.sync(bots)
end

function TablePlayers.anyHuman(list: { Entry }): boolean
	for _, p in list do
		if not p.bot then
			return true
		end
	end
	return false
end

-- Which of the players this person is; nil in the audience.
function TablePlayers.indexOf(list: { Entry }, player: Player): number?
	for i, p in list do
		if p.id == player.UserId then
			return i
		end
	end
	return nil
end

-- Matches the players to the people in the seats. Returns whether anything changed, and which
-- players an AI player has just taken over.
function TablePlayers.follow(list: { Entry }, left: Left): (boolean, { number })
	local changed, taken = false, {}
	for i, p in list do
		local userId = SeatService.tableOccupant(p.seat)
		local person = if userId ~= 0 and not left[userId] then Players:GetPlayerByUserId(userId) else nil
		if person and person.UserId ~= p.id then
			p.id, p.name, p.bot, p.picks, p.missed = person.UserId, person.DisplayName, false, 0, 0
			changed = true
		elseif not person and not p.bot then
			p.id, p.name, p.bot, p.missed = -100 - p.seat, TableGame.standInName(p.name), true, 0
			changed = true
			table.insert(taken, i)
		end
	end
	return changed, taken
end

-- Whether the table still waits for this player's pick after `waited` seconds. Someone who
-- keeps missing them is away and gets less time.
function TablePlayers.waitFor(p: Entry, waited: number): boolean
	return p.missed < AWAY_AFTER or waited < AWAY_WAIT
end

-- The House Prize for the winner, and what everyone who played earns for a match.
function TablePlayers.reward(list: { Entry }, gameId: string, winner: number, prize: number, solo: boolean)
	for i, p in list do
		local player = if p.bot then nil else Players:GetPlayerByUserId(p.id)
		if player and p.picks > 0 then
			if i == winner then
				if not solo or ChipService.takeSoloPrize(player) then
					ChipService.give(player, prize, "house prize")
				else
					NetServer.fire(
						"Economy_Notice",
						player,
						"You won! Solo House Prizes are used up for this hour."
					)
				end
			end
			EconomyService.gameReward(player, Games.byId[gameId].name, i == winner, solo)
		end
	end
end

-- Calls `onSeats` whenever someone sits down, gets up or leaves, and `onJoin` for everyone
-- who is or comes into the room.
function TablePlayers.watch(onSeats: () -> (), onJoin: (Player) -> ())
	local function add(player: Player)
		player:GetAttributeChangedSignal("HR_Spot"):Connect(function()
			task.defer(onSeats)
		end)
		onJoin(player)
	end
	for _, player in Players:GetPlayers() do
		add(player)
	end
	Players.PlayerAdded:Connect(add)
	Players.PlayerRemoving:Connect(function()
		task.delay(0.2, onSeats) -- after SeatService has freed the seat
	end)
end

return TablePlayers
