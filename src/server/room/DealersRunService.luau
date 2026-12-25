--!strict
-- Runs Dealer's Run at the room's table (rules: Shared/Games/DealersRun).
--
-- Everyone at the table plays every run; AI players take as many of the free seats as
-- whoever picked the game asked for. The dealer shuffles, turns two cards, and from then on
-- everyone still in picks Stay or Leave before each card.
--
-- The server holds the deck and the picks. A pick is never sent to anyone until all of them
-- are shown; until then players only see who has picked. A card is sent the moment the dealer
-- turns it, when nobody can pick any more.
--
-- Who plays, bots, leaving and the House Prize: TablePlayers.
--
-- Remotes: Run_State (to everyone), Run_Pick (from players).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DealersRun = require(ReplicatedStorage.Shared.Games.DealersRun)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local TableGame = require(script.Parent.TableGame)
local TablePlayers = require(script.Parent.TablePlayers)

local DealersRunService = {}

local NAME = "DealersRun"
local BOT_THINKS = { 1.6, 6 } -- seconds an AI player takes to pick
local BOT_THINKS_ALONE = { 0.6, 2 } -- the same when no person is in the run any more
local START_LEAD = 0.2 -- a phase starts this long after it is sent, so nobody misses its start
local LAG_ALLOWANCE = 0.4 -- a pick may arrive this late
local OVER_TIME = 8

type Phase = "shuffle" | "flip" | "pick" | "show" | "safe" | "over"
type Match = {
	phase: Phase,
	at: number, -- server time this phase began
	players: { TablePlayers.Entry },
	run: DealersRun.Run,
	turn: number, -- counts every pick of the match
	flip: { [string]: any }?,
	show: { [string]: any }?,
	winner: number?,
	solo: boolean,
	left: TablePlayers.Left,
}

local match: Match? = nil
local rng: any = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function view(m: Match): { [string]: any }
	local run = m.run
	local players = {}
	for i, p in m.players do
		local score = run.players[i]
		players[i] = {
			id = p.id,
			name = p.name,
			bot = p.bot,
			seat = p.seat,
			score = score.score,
			live = score.live,
			got = score.got,
			caught = score.caught,
			locked = score.pick ~= nil,
		}
	end
	return {
		active = true,
		phase = m.phase,
		at = m.at,
		number = run.number,
		last = DealersRun.isLast(run),
		tied = run.tied,
		players = players,
		out = run.out,
		pile = run.pile,
		bad = DealersRun.bad(run),
		cards = #run.deck,
		turn = m.turn,
		flip = m.flip,
		show = m.show,
		winner = m.winner,
		prize = DealersRun.PRIZE,
	}
end

local function broadcast()
	local m = match
	NetServer.fireAll("Run_State", if m then view(m) else { active = false })
end

local function stop()
	match = nil
	TablePlayers.showBots({})
	broadcast()
	TableGame.release(NAME)
end

local function enter(m: Match, phase: Phase)
	m.phase = phase
	m.at = now() + START_LEAD
	broadcast()
end

-- Runs `nextStep` once this phase has lasted `seconds`, unless the match has ended.
local function after(m: Match, seconds: number, nextStep: (Match) -> ())
	task.delay(m.at + seconds - now(), function()
		if match == m then
			nextStep(m)
		end
	end)
end

local startRun: (Match) -> ()
local nextCard: (Match) -> ()

local function finishMatch(m: Match, winner: number)
	m.winner = winner
	enter(m, "over")
	TablePlayers.reward(m.players, NAME, winner, DealersRun.PRIZE, m.solo)
	Log.info("Run", `match over, winner {m.players[winner].name}`)
	after(m, OVER_TIME, stop)
end

local function endRun(m: Match)
	local winner = DealersRun.winner(m.run)
	if winner then
		finishMatch(m, winner)
	elseif TablePlayers.anyHuman(m.players) then
		startRun(m)
	else
		stop()
	end
end

local function showPicks(m: Match)
	local run = m.run
	local picks = {}
	for _, i in DealersRun.live(run) do
		local pick = run.players[i].pick
		local p = m.players[i]
		p.missed = if pick == nil then p.missed + 1 else 0
		table.insert(picks, { index = i, leave = pick == true })
	end
	local before = run.pile
	local split = DealersRun.settle(run)
	m.show = { picks = picks, left = split.left, each = split.each, before = before }
	enter(m, "show")
	after(m, DealersRun.SHOW_TIME, function()
		if #DealersRun.live(run) > 0 then
			nextCard(m)
			return
		end
		-- Nobody is left in the run: show what they got away from.
		local card = run.deck[#run.deck]
		m.show = { next = card, repeats = table.find(run.out, card) ~= nil }
		enter(m, "safe")
		after(m, DealersRun.SAFE_TIME, endRun)
	end)
end

-- Everyone in the run has picked, or the people who haven't are away.
local function allIn(m: Match, waited: number): boolean
	for i, p in m.players do
		local score = m.run.players[i]
		if score.live and score.pick == nil and TablePlayers.waitFor(p, waited) then
			return false
		end
	end
	return true
end

local function planBot(m: Match, index: number)
	local range = BOT_THINKS_ALONE
	for i, p in m.players do
		if not p.bot and m.run.players[i].live then
			range = BOT_THINKS
		end
	end
	local turn = m.turn
	local entry = m.players[index]
	task.delay(rng:NextNumber(range[1], range[2]), function()
		if match ~= m or m.phase ~= "pick" or m.turn ~= turn or not entry.bot then
			return
		end
		local leave = rng:NextNumber() < DealersRun.leaveChance(m.run, index, entry.nerve)
		if DealersRun.choose(m.run, index, leave) then
			broadcast()
		end
	end)
end

local function startPick(m: Match)
	m.turn += 1
	m.show, m.flip = nil, nil
	enter(m, "pick")
	for _, i in DealersRun.live(m.run) do
		if m.players[i].bot then
			planBot(m, i)
		end
	end
	local turn = m.turn
	task.spawn(function()
		while match == m and m.turn == turn do
			local waited = now() - m.at
			if waited >= DealersRun.THINK_TIME + LAG_ALLOWANCE then
				break
			elseif allIn(m, waited) then
				task.wait(DealersRun.LOCKED_TIME)
				break
			end
			task.wait(0.1)
		end
		if match == m and m.turn == turn then
			showPicks(m)
		end
	end)
end

nextCard = function(m: Match)
	local run = m.run
	local risk, before = DealersRun.risk(run), run.pile
	local flip = DealersRun.flip(run)
	m.show = nil
	m.flip = {
		card = flip.card,
		worth = flip.worth,
		hit = flip.hit,
		lost = flip.lost,
		risk = risk,
		before = before, -- shown until the card is turned, so the total gives nothing away
	}
	enter(m, "flip")
	local _, turned = DealersRun.turnTimes(risk)
	if flip.hit then
		after(m, turned + DealersRun.CAUGHT_TIME, endRun)
	else
		after(m, turned + DealersRun.READ_TIME, if #run.out < 2 then nextCard else startPick)
	end
end

startRun = function(m: Match)
	DealersRun.deal(m.run, rng)
	m.show, m.flip = nil, nil
	enter(m, "shuffle")
	after(m, DealersRun.SHUFFLE_TIME, nextCard)
end

export type Result = { ok: boolean, message: string? }

-- Starts a match with everyone at the table and up to `bots` AI players.
function DealersRunService.begin(player: Player, bots: number): Result
	local list, humans, problem = TablePlayers.lineUp(NAME, bots)
	if not list then
		return { ok = false, message = problem }
	end
	if not TableGame.claim(NAME) then
		return { ok = false, message = "A game is already running at the table." }
	end
	local m: Match = {
		phase = "shuffle",
		at = now(),
		players = list,
		run = DealersRun.new(#list),
		turn = 0,
		solo = humans == 1,
		left = {},
	}
	match = m
	Log.info("Run", `{player.Name} started a match: {#list} players, {humans} people`)
	TablePlayers.showBots(list)
	startRun(m)
	return { ok = true }
end

local function onPick(player: Player, turn: number, leave: boolean)
	local m = match
	if not m or m.phase ~= "pick" or m.turn ~= turn then
		return
	end
	for i, p in m.players do
		if p.id == player.UserId and DealersRun.choose(m.run, i, leave) then
			p.picks += 1
			broadcast()
		end
	end
end

-- Keeps the players matched to the people in the seats: leaving hands your score to an AI
-- player, sitting down in an AI player's seat takes over its score.
local function onSeats()
	local m = match
	if not m then
		return
	end
	local changed, taken = TablePlayers.follow(m.players, m.left)
	for _, i in taken do
		if m.phase == "pick" and m.run.players[i].live then
			planBot(m, i)
		end
	end
	if not changed then
		return
	end
	if TablePlayers.anyHuman(m.players) then
		TablePlayers.showBots(m.players)
		broadcast()
	else
		Log.info("Run", "only AI players left: match stopped")
		stop()
	end
end

-- Leave game: an AI player plays on for this person and they stay in their seat. With only
-- AI players left the match ends.
function DealersRunService.leave(player: Player): Result
	local m = match
	if not (m and TablePlayers.isIn(m.players, player)) then
		return { ok = false, message = "You're not playing in this game." }
	end
	if m.phase == "over" then
		return { ok = false, message = "The game is already finishing." }
	end
	m.left[player.UserId] = true
	Log.info("Run", `{player.Name} left the game`)
	onSeats()
	if match == m then
		TableGame.announceLeave(player)
	end
	return { ok = true }
end

function DealersRunService.init()
	NetServer.on("Run_Pick", onPick)
end

function DealersRunService.start()
	TablePlayers.watch(onSeats, function(player)
		if match then
			NetServer.fire("Run_State", player, view(match :: Match))
		end
	end)
end

return DealersRunService
