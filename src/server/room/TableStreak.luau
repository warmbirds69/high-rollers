--!strict
-- The room's streak and its House Prize (rules: Shared/Games/Streak), and the vote on playing
-- again after a match. Everyone who sits at the table can vote. Players who say no, sit the
-- next match out.
--
-- Remotes: Streak_Vote (to everyone), Streak_Cast (from players).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Streak = require(ReplicatedStorage.Shared.Games.Streak)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local SeatService = require(script.Parent.SeatService)

local TableStreak = {}

local LAG_ALLOWANCE = 0.4 -- a vote may arrive this late

export type Out = { [number]: boolean } -- UserIds of people who sit the next match out

type Vote = {
	at: number, -- server time it began
	votes: { [number]: boolean }, -- by UserId
	result: boolean?,
}

local rng = Random.new()
local streak = Streak.new()
local vote: Vote? = nil

-- A match of `game` starts: its House Prize, what that is without a Golden Game, and which
-- match in a row it is.
function TableStreak.begin(game: string): (number, number, number)
	Streak.begin(streak, game)
	return Streak.prize(streak), Streak.usual(streak), streak.games + 1
end

function TableStreak.won()
	Streak.won(streak, rng:NextNumber())
end

function TableStreak.stop()
	Streak.stop(streak)
end

-- The people at the table, in seat order.
local function voters(): { number }
	local list = {}
	for seat = 1, SeatService.tableSeatCount() do
		local userId = SeatService.tableOccupant(seat)
		if userId ~= 0 and Players:GetPlayerByUserId(userId) then
			table.insert(list, userId)
		end
	end
	return list
end

local function count(v: Vote): (number, number, number)
	local yes, no, waiting = 0, 0, 0
	for _, userId in voters() do
		local own = v.votes[userId]
		if own == nil then
			waiting += 1
		elseif own then
			yes += 1
		else
			no += 1
		end
	end
	return yes, no, waiting
end

local function view(): { [string]: any }
	local v = vote
	if not v then
		return { active = false }
	end
	local list = {}
	for _, userId in voters() do
		table.insert(list, { id = userId, vote = v.votes[userId] })
	end
	return {
		active = true,
		at = v.at,
		voters = list,
		result = v.result,
		games = streak.games,
		prize = Streak.usual(streak), -- a Golden Game stays a surprise
	}
end

local function send()
	NetServer.fireAll("Streak_Vote", view())
end

-- Asks the table to play again; waits for the answer. `isOn`: whether the match it comes after
-- is still there. Returns nil when it isn't any more, or else the result and who said no.
function TableStreak.ask(isOn: () -> boolean): (boolean?, Out)
	local v: Vote = { at = workspace:GetServerTimeNow(), votes = {}, result = nil }
	vote = v
	send()
	local seen = #voters()
	while isOn() do
		local _, _, waiting = count(v)
		if waiting == 0 or workspace:GetServerTimeNow() - v.at >= Streak.VOTE_TIME + LAG_ALLOWANCE then
			break
		end
		task.wait(0.1)
		if #voters() ~= seen then -- someone sat down or left
			seen = #voters()
			send()
		end
	end
	local result: boolean? = nil
	if isOn() then
		local yes, no = count(v)
		local passed = Streak.passes(yes, no)
		result = passed
		v.result = passed
		Log.info("Streak", `play again: {yes} yes, {no} no`)
		send()
		task.wait(Streak.RESULT_TIME)
		if not isOn() then
			result = nil
		end
	end
	vote = nil
	send()
	local out: Out = {}
	for userId, own in v.votes do
		if not own then
			out[userId] = true
		end
	end
	return result, out
end

function TableStreak.init()
	NetServer.on("Streak_Cast", function(player: Player, yes: boolean)
		local v = vote
		if v and v.result == nil and table.find(voters(), player.UserId) then
			v.votes[player.UserId] = yes
			send()
		end
	end)
end

function TableStreak.start()
	local function onJoin(player: Player)
		if vote then
			NetServer.fire("Streak_Vote", player, view())
		end
	end
	Players.PlayerAdded:Connect(onJoin)
end

return TableStreak
