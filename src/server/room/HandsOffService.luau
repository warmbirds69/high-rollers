--!strict
-- Runs Hands Off at the room's table (rules: Shared/Games/HandsOff; the clock, the picks and
-- the players: TableMatch). Everyone plays every round: the piles grow, everyone secretly
-- grabs one, and all the picks are shown at once. Whoever doesn't pick in time gets a pile at
-- random.
--
-- Remotes: Grab_State (to everyone), Grab_Pick (from players).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HandsOff = require(ReplicatedStorage.Shared.Games.HandsOff)
local TableMatch = require(script.Parent.TableMatch)

local rng = Random.new()
local host: any = nil

local function showPicks(m: TableMatch.Match)
	for _, i in HandsOff.live(m.play) do
		HandsOff.choose(m.play, i, rng:NextInteger(1, #m.play.piles)) -- only if they have none
	end
	local outcomes = HandsOff.settle(m.play)
	m.show = { piles = outcomes }
	host.enter(m, "show")
	local _, total = HandsOff.beats(outcomes)
	host.after(m, total, host.endRound)
end

local function startRound(m: TableMatch.Match)
	HandsOff.deal(m.play)
	m.show = nil
	host.enter(m, "deal")
	host.after(m, if m.play.number == 1 then HandsOff.OPEN_TIME else HandsOff.DEAL_TIME, function()
		host.pick(m, showPicks)
	end)
end

host = TableMatch.new({
	name = "HandsOff",
	remote = "Grab",
	prize = HandsOff.PRIZE,
	secret = {
		think = HandsOff.THINK_TIME,
		locked = HandsOff.LOCKED_TIME,
		choose = HandsOff.choose,
		bot = HandsOff.botPick,
	},
	new = HandsOff.new,
	first = startRound,
	winner = HandsOff.winner,
	view = function(m, state)
		state.last = HandsOff.isLast(m.play)
		state.base = m.play.base
		state.piles = m.play.piles
	end,
})

return host
