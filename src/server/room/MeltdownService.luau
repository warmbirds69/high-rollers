--!strict
-- Runs Meltdown at the room's table (rules: Shared/Games/Meltdown; the clock, the picks and
-- the players: TableMatch). The spark spins, and as long as it stops on cool slices everyone
-- still in picks Stay or Leave before the next spin.
--
-- Where the spark stops is decided and sent the moment it starts to run, when nobody can pick
-- any more.
--
-- Remotes: Melt_State (to everyone), Melt_Pick (from players).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Meltdown = require(ReplicatedStorage.Shared.Games.Meltdown)
local TableMatch = require(script.Parent.TableMatch)

local rng: any = Random.new()
local host: any = nil
local spin: (TableMatch.Match) -> ()

local function showPicks(m: TableMatch.Match)
	local match: Meltdown.Match = m.play
	local picks = {}
	for _, i in Meltdown.live(match) do
		table.insert(picks, { index = i, leave = match.players[i].pick == true })
	end
	local before = match.pile
	local split = Meltdown.settle(match, rng)
	m.show = {
		picks = picks,
		left = split.left,
		each = split.each,
		melted = split.melted,
		before = before,
	}
	host.enter(m, "show")
	host.after(m, Meltdown.SHOW_TIME + #split.melted * Meltdown.MELT_STEP, function()
		if #Meltdown.live(match) > 0 then
			spin(m)
		else
			m.show = nil
			host.enter(m, "clear")
			host.after(m, Meltdown.CLEAR_TIME, host.endRound)
		end
	end)
end

spin = function(m: TableMatch.Match)
	local match: Meltdown.Match = m.play
	local risk, before = Meltdown.risk(match), match.pile
	local result = Meltdown.spin(match, rng)
	m.show = nil
	m.flip = {
		slice = result.slice,
		off = result.off,
		hit = result.hit,
		added = result.added,
		lost = result.lost,
		risk = risk,
		before = before, -- shown until the spark stops, so the total gives nothing away
	}
	host.enter(m, "spin")
	local time = Meltdown.spinTime(risk)
	if result.hit then
		host.after(m, time + Meltdown.MELT_TIME, host.endRound)
	else
		host.after(m, time + Meltdown.READ_TIME, function()
			host.pick(m, showPicks)
		end)
	end
end

local function startRound(m: TableMatch.Match)
	Meltdown.deal(m.play, rng)
	m.show, m.flip = nil, nil
	host.enter(m, "deal")
	host.after(m, if m.play.number == 1 then Meltdown.OPEN_TIME else Meltdown.DEAL_TIME, spin)
end

host = TableMatch.new({
	name = "Meltdown",
	remote = "Melt",
	prize = Meltdown.PRIZE,
	secret = {
		think = Meltdown.THINK_TIME,
		locked = Meltdown.LOCKED_TIME,
		choose = Meltdown.choose,
		bot = function(match, index, nerve, random)
			return random:NextNumber() < Meltdown.leaveChance(match, index, nerve)
		end,
	},
	new = Meltdown.new,
	first = startRound,
	winner = Meltdown.winner,
	view = function(m, state)
		local match: Meltdown.Match = m.play
		state.last = Meltdown.isLast(match)
		state.slices = match.slices
		state.hot = match.hot
		state.pile = match.pile
		state.share = Meltdown.share(match)
		state.adds = Meltdown.adds(match)
	end,
})

return host
