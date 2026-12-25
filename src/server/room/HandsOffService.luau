--!strict
-- Runs Hands Off at the room's table (rules: Shared/Games/HandsOff).
--
-- Everyone at the table plays every round: the piles grow, everyone secretly grabs one, and
-- all the picks are shown at once. A pick is never sent to anyone until then; before that
-- players only see who has picked. Whoever doesn't pick in time gets a pile at random.
--
-- Who plays, bots, leaving and the House Prize: TablePlayers.
--
-- Remotes: Grab_State (to everyone), Grab_Pick (from players).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HandsOff = require(ReplicatedStorage.Shared.Games.HandsOff)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local TableGame = require(script.Parent.TableGame)
local TablePlayers = require(script.Parent.TablePlayers)

local HandsOffService = {}

local NAME = "HandsOff"
local BOT_THINKS = { 1.6, 6 } -- seconds an AI player takes to pick
local BOT_THINKS_ALONE = { 0.6, 2 } -- the same when no person plays this round
local START_LEAD = 0.2 -- a phase starts this long after it is sent, so nobody misses its start
local LAG_ALLOWANCE = 0.4 -- a pick may arrive this late
local OVER_TIME = 8

type Phase = "deal" | "pick" | "show" | "over"
type State = {
	phase: Phase,
	at: number, -- server time this phase began
	players: { TablePlayers.Entry },
	match: HandsOff.Match,
	show: { [string]: any }?,
	winner: number?,
	solo: boolean,
	left: TablePlayers.Left,
}

local current: State? = nil
local rng: any = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function view(s: State): { [string]: any }
	local match = s.match
	local players = {}
	for i, p in s.players do
		local score = match.players[i]
		players[i] = {
			id = p.id,
			name = p.name,
			bot = p.bot,
			seat = p.seat,
			score = score.score,
			live = score.live,
			got = score.got,
			locked = score.pick ~= nil,
		}
	end
	return {
		active = true,
		phase = s.phase,
		at = s.at,
		number = match.number,
		last = HandsOff.isLast(match),
		tied = match.tied,
		players = players,
		base = match.base,
		piles = match.piles,
		show = s.show,
		winner = s.winner,
		prize = HandsOff.PRIZE,
	}
end

local function broadcast()
	local s = current
	NetServer.fireAll("Grab_State", if s then view(s) else { active = false })
end

local function stop()
	current = nil
	TablePlayers.showBots({})
	broadcast()
	TableGame.release(NAME)
end

local function enter(s: State, phase: Phase)
	s.phase = phase
	s.at = now() + START_LEAD
	broadcast()
end

-- Runs `nextStep` once this phase has lasted `seconds`, unless the match has ended.
local function after(s: State, seconds: number, nextStep: (State) -> ())
	task.delay(s.at + seconds - now(), function()
		if current == s then
			nextStep(s)
		end
	end)
end

local startRound: (State) -> ()

local function finishMatch(s: State, winner: number)
	s.winner = winner
	enter(s, "over")
	TablePlayers.reward(s.players, NAME, winner, HandsOff.PRIZE, s.solo)
	Log.info("Grab", `match over, winner {s.players[winner].name}`)
	after(s, OVER_TIME, stop)
end

local function endRound(s: State)
	local winner = HandsOff.winner(s.match)
	if winner then
		finishMatch(s, winner)
	elseif TablePlayers.anyHuman(s.players) then
		startRound(s)
	else
		stop()
	end
end

local function showPicks(s: State)
	local match = s.match
	for _, i in HandsOff.live(match) do
		local p = s.players[i]
		if match.players[i].pick then
			p.missed = 0
		else
			p.missed += 1
			HandsOff.choose(match, i, rng:NextInteger(1, #match.piles))
		end
	end
	local outcomes = HandsOff.settle(match)
	s.show = { piles = outcomes }
	enter(s, "show")
	local _, total = HandsOff.beats(outcomes)
	after(s, total, endRound)
end

-- Everyone has picked, or the people who haven't are away.
local function allIn(s: State, waited: number): boolean
	for i, p in s.players do
		local score = s.match.players[i]
		if score.live and score.pick == nil and TablePlayers.waitFor(p, waited) then
			return false
		end
	end
	return true
end

local function planBot(s: State, index: number)
	local range = BOT_THINKS_ALONE
	for i, p in s.players do
		if not p.bot and s.match.players[i].live then
			range = BOT_THINKS
		end
	end
	local round = s.match.number
	local entry = s.players[index]
	task.delay(rng:NextNumber(range[1], range[2]), function()
		if current ~= s or s.phase ~= "pick" or s.match.number ~= round or not entry.bot then
			return
		end
		if HandsOff.choose(s.match, index, HandsOff.botPick(s.match, index, entry.nerve, rng)) then
			broadcast()
		end
	end)
end

local function startPick(s: State)
	enter(s, "pick")
	for _, i in HandsOff.live(s.match) do
		if s.players[i].bot then
			planBot(s, i)
		end
	end
	task.spawn(function()
		while current == s do
			local waited = now() - s.at
			if waited >= HandsOff.THINK_TIME + LAG_ALLOWANCE then
				break
			elseif allIn(s, waited) then
				task.wait(HandsOff.LOCKED_TIME)
				break
			end
			task.wait(0.1)
		end
		if current == s then
			showPicks(s)
		end
	end)
end

startRound = function(s: State)
	HandsOff.deal(s.match)
	s.show = nil
	enter(s, "deal")
	after(s, if s.match.number == 1 then HandsOff.OPEN_TIME else HandsOff.DEAL_TIME, startPick)
end

export type Result = { ok: boolean, message: string? }

-- Starts a match with everyone at the table and up to `bots` AI players.
function HandsOffService.begin(player: Player, bots: number): Result
	local list, humans, problem = TablePlayers.lineUp(NAME, bots)
	if not list then
		return { ok = false, message = problem }
	end
	if not TableGame.claim(NAME) then
		return { ok = false, message = "A game is already running at the table." }
	end
	local s: State = {
		phase = "deal",
		at = now(),
		players = list,
		match = HandsOff.new(#list),
		solo = humans == 1,
		left = {},
	}
	current = s
	Log.info("Grab", `{player.Name} started a match: {#list} players, {humans} people`)
	TablePlayers.showBots(list)
	startRound(s)
	return { ok = true }
end

local function onPick(player: Player, round: number, pile: number)
	local s = current
	if not s or s.phase ~= "pick" or s.match.number ~= round then
		return
	end
	for i, p in s.players do
		if p.id == player.UserId and HandsOff.choose(s.match, i, pile) then
			p.picks += 1
			broadcast()
		end
	end
end

-- Keeps the players matched to the people in the seats: leaving hands your score to an AI
-- player, sitting down in an AI player's seat takes over its score.
local function onSeats()
	local s = current
	if not s then
		return
	end
	local changed, taken = TablePlayers.follow(s.players, s.left)
	for _, i in taken do
		if s.phase == "pick" and s.match.players[i].live then
			planBot(s, i)
		end
	end
	if not changed then
		return
	end
	if TablePlayers.anyHuman(s.players) then
		TablePlayers.showBots(s.players)
		broadcast()
	else
		Log.info("Grab", "only AI players left: match stopped")
		stop()
	end
end

-- Leave game: an AI player plays on for this person and they stay in their seat. With only
-- AI players left the match ends.
function HandsOffService.leave(player: Player): Result
	local s = current
	if not (s and TablePlayers.isIn(s.players, player)) then
		return { ok = false, message = "You're not playing in this game." }
	end
	if s.phase == "over" then
		return { ok = false, message = "The game is already finishing." }
	end
	s.left[player.UserId] = true
	Log.info("Grab", `{player.Name} left the game`)
	onSeats()
	if current == s then
		TableGame.announceLeave(player)
	end
	return { ok = true }
end

function HandsOffService.init()
	NetServer.on("Grab_Pick", onPick)
end

function HandsOffService.start()
	TablePlayers.watch(onSeats, function(player)
		if current then
			NetServer.fire("Grab_State", player, view(current :: State))
		end
	end)
end

return HandsOffService
