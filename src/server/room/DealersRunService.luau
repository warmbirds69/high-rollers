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
-- The House Prize is put up by the house; nobody pays in. Sitting down at an AI player's seat
-- takes over its score, and an AI player takes over when someone leaves theirs. Whoever presses
-- Leave game keeps their seat; an AI player plays on for them.
--
-- Remotes: Run_State (to everyone), Run_Pick (from players).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DealersRun = require(ReplicatedStorage.Shared.Games.DealersRun)
local Games = require(ReplicatedStorage.Shared.Config.Games)
local TableFill = require(ReplicatedStorage.Shared.Room.TableFill)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local EconomyService = require(script.Parent.Parent.Common.EconomyService)
local SeatService = require(script.Parent.SeatService)
local ChipService = require(script.Parent.ChipService)
local TableBots = require(script.Parent.TableBots)
local TableGame = require(script.Parent.TableGame)

local DealersRunService = {}

local NAME = "DealersRun"
local TITLE = "Dealer's Run"
local BOT_NAMES = { "Ace", "Velvet", "Diesel", "Pearl", "Smoke", "Ruby", "Onyx", "Domino", "Lux" }
local BOT_NERVE = { 0.7, 1.5 } -- each AI player's own, careful to daring
local BOT_THINKS = { 1.6, 6 } -- seconds an AI player takes to pick
local BOT_THINKS_ALONE = { 0.6, 2 } -- the same when no person is in the run any more
local START_LEAD = 0.2 -- a phase starts this long after it is sent, so nobody misses its start
local LAG_ALLOWANCE = 0.4 -- a pick may arrive this late
local AWAY_AFTER = 2 -- picks missed in a row before the table stops waiting for someone
local AWAY_WAIT = 3 -- seconds it still gives them
local OVER_TIME = 8

type Entry = {
	id: number,
	name: string,
	bot: boolean,
	seat: number,
	nerve: number,
	picks: number, -- made by the person in this seat
	missed: number, -- in a row
}
type Phase = "shuffle" | "flip" | "pick" | "show" | "safe" | "over"
type Match = {
	phase: Phase,
	at: number, -- server time this phase began
	players: { Entry },
	run: DealersRun.Run,
	turn: number, -- counts every pick of the match
	flip: { [string]: any }?,
	show: { [string]: any }?,
	winner: number?,
	solo: boolean,
	left: { [number]: boolean }, -- UserIds of people who pressed Leave game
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

local function syncBots()
	local bots = {}
	if match then
		for _, p in (match :: Match).players do
			if p.bot then
				table.insert(bots, { seat = p.seat, name = p.name })
			end
		end
	end
	TableBots.sync(bots)
end

local function stop()
	match = nil
	syncBots()
	broadcast()
	TableGame.release(NAME)
end

local function humansHere(m: Match): boolean
	for _, p in m.players do
		if not p.bot then
			return true
		end
	end
	return false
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
	for i, p in m.players do
		local player = if p.bot then nil else Players:GetPlayerByUserId(p.id)
		if player and p.picks > 0 then
			if i == winner then
				if not m.solo or ChipService.takeSoloPrize(player) then
					ChipService.give(player, DealersRun.PRIZE, "house prize")
				else
					NetServer.fire(
						"Economy_Notice",
						player,
						"You won! Solo House Prizes are used up for this hour."
					)
				end
			end
			EconomyService.gameReward(player, TITLE, i == winner, m.solo)
		end
	end
	Log.info("Run", `match over, winner {m.players[winner].name}`)
	after(m, OVER_TIME, stop)
end

local function endRun(m: Match)
	local winner = DealersRun.winner(m.run)
	if winner then
		finishMatch(m, winner)
	elseif humansHere(m) then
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
		if score.live and score.pick == nil and (p.missed < AWAY_AFTER or waited < AWAY_WAIT) then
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
	local list: { Entry } = {}
	local free = {}
	for seat = 1, SeatService.tableSeatCount() do
		local userId = SeatService.tableOccupant(seat)
		local person = if userId ~= 0 then Players:GetPlayerByUserId(userId) else nil
		if person and #list < DealersRun.MAX_PLAYERS then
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
	local entry = Games.byId.DealersRun
	local limits = { seats = SeatService.tableSeatCount(), min = entry.min, max = entry.max }
	local problem = TableFill.problem(entry.name, humans, bots, limits)
	if problem then
		return { ok = false, message = problem }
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
	syncBots()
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
	local changed = false
	for i, p in m.players do
		local userId = SeatService.tableOccupant(p.seat)
		local person = if userId ~= 0 and not m.left[userId] then Players:GetPlayerByUserId(userId) else nil
		if person and person.UserId ~= p.id then
			p.id, p.name, p.bot, p.picks, p.missed = person.UserId, person.DisplayName, false, 0, 0
			changed = true
		elseif not person and not p.bot then
			p.id, p.name, p.bot, p.missed = -100 - p.seat, TableGame.standInName(p.name), true, 0
			changed = true
			if m.phase == "pick" and m.run.players[i].live then
				planBot(m, i)
			end
		end
	end
	if not changed then
		return
	end
	if humansHere(m) then
		syncBots()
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
	local playing = false
	if m then
		for _, p in m.players do
			playing = playing or p.id == player.UserId
		end
	end
	if not (m and playing) then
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
	local function watch(player: Player)
		player:GetAttributeChangedSignal("HR_Spot"):Connect(function()
			task.defer(onSeats)
		end)
		if match then
			NetServer.fire("Run_State", player, view(match :: Match))
		end
	end
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function()
		task.delay(0.2, onSeats) -- after SeatService has freed the seat
	end)
end

return DealersRunService
