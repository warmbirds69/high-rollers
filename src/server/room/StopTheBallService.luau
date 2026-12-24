--!strict
-- Runs Stop the Ball at the room's table (rules: Shared/Games/StopTheBall).
--
-- Everyone at the table gets a ball; AI players take as many of the free seats as whoever
-- picked the game asked for. The dealer slams
-- the wheel down, then rounds run until one ball is left: the furthest from the target go
-- out each round, and a knocked-out player picks how the next one is played.
--
-- The server decides everything and sends only the start of each round and each brake;
-- every client plays the same round from those. A press counts from the moment the player
-- saw it (up to LAG_ALLOWANCE ago), so a slow connection doesn't move their ball.
--
-- The House Prize is put up by the house; nobody pays in. Sitting down at an AI player's
-- seat takes over its ball, and an AI player takes over when someone leaves theirs. Whoever
-- presses Leave game keeps their seat; an AI player plays their ball from then on.
--
-- Remotes: Ball_State, Ball_Brake (to everyone), Ball_Press, Ball_Pick (from players).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local StopTheBall = require(ReplicatedStorage.Shared.Games.StopTheBall)
local Games = require(ReplicatedStorage.Shared.Config.Games)
local TableFill = require(ReplicatedStorage.Shared.Room.TableFill)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local EconomyService = require(script.Parent.Parent.Common.EconomyService)
local SeatService = require(script.Parent.SeatService)
local ChipService = require(script.Parent.ChipService)
local TableBots = require(script.Parent.TableBots)
local TableGame = require(script.Parent.TableGame)

local StopTheBallService = {}

local NAME = "StopTheBall"
local BOT_NAMES = { "Ace", "Velvet", "Diesel", "Pearl", "Smoke", "Ruby", "Onyx", "Domino", "Lux" }
local BOT_SKILL = { 0.045, 0.15 } -- each AI player's usual error in seconds, sharp to relaxed
local LAG_ALLOWANCE = 0.45 -- seconds
local BOT_LEAD = 0.4 -- AI brakes are sent this early, so nobody sees them late
local SETTLE = 0.7 -- pause between the last ball stopping and the result
local RESULT_TIME = 5
local OVER_TIME = 8

type Entry = {
	id: number,
	name: string,
	bot: boolean,
	seat: number,
	out: number?,
	skill: number,
	presses: number,
}
type Match = {
	phase: "slam" | "round" | "result" | "over",
	at: number, -- server time this phase began (for a round: when braking opens)
	players: { Entry },
	number: number,
	round: StopTheBall.Round?,
	rank: { StopTheBall.Place }?,
	lost: { number }?,
	twists: { StopTheBall.Twist }, -- not played yet
	picker: number?, -- the knocked-out player choosing the next twist
	nextTwist: StopTheBall.Twist?,
	picked: boolean,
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
	local players = {}
	for i, p in m.players do
		players[i] = { id = p.id, name = p.name, bot = p.bot, seat = p.seat, out = p.out }
	end
	local brakes = {}
	if m.round then
		for index, tick in m.round.brakes do
			table.insert(brakes, { index = index, tick = tick })
		end
	end
	return {
		active = true,
		phase = m.phase,
		at = m.at,
		number = m.number,
		players = players,
		params = m.round and m.round.params,
		brakes = brakes,
		rank = m.rank,
		lost = m.lost,
		picker = m.picker,
		options = if m.picker then m.twists else nil,
		nextTwist = m.nextTwist,
		picked = m.picked,
		winner = m.winner,
		prize = StopTheBall.PRIZE,
	}
end

local function broadcast()
	local m = match
	local bots = {}
	if m then
		for _, p in m.players do
			if p.bot then
				table.insert(bots, { seat = p.seat, name = p.name })
			end
		end
	end
	TableBots.sync(bots)
	NetServer.fireAll("Ball_State", if m then view(m) else { active = false })
end

local function stop()
	match = nil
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

local function brake(m: Match, index: number, tick: number): boolean
	local round = m.round
	if m.phase ~= "round" or not round or not StopTheBall.brake(round, index, tick) then
		return false
	end
	NetServer.fireAll("Ball_Brake", { round = m.number, index = index, tick = tick })
	return true
end

-- Plans an AI player's brake for this round, from now on.
local function planBot(m: Match, index: number)
	local round = m.round
	if not round or m.phase ~= "round" or m.players[index].out or round.brakes[index] then
		return
	end
	local from = math.max(0, math.ceil((now() - m.at) / StopTheBall.TICK))
	if from >= StopTheBall.WINDOW_TICKS then
		return
	end
	local entry = m.players[index]
	local tick = StopTheBall.botTick(round.params, index, entry.skill, rng, from)
	task.delay(m.at + tick * StopTheBall.TICK - BOT_LEAD - now(), function()
		if match == m and m.round == round and entry.bot then
			brake(m, index, tick)
		end
	end)
end

local startRound: (Match, StopTheBall.Twist) -> ()

local function finishMatch(m: Match, winner: number)
	m.phase = "over"
	m.at = now()
	m.winner = winner
	m.picker = nil
	broadcast()
	for i, p in m.players do
		local player = if p.bot then nil else Players:GetPlayerByUserId(p.id)
		if player and p.presses > 0 then
			if i == winner then
				if not m.solo or ChipService.takeSoloPrize(player) then
					ChipService.give(player, StopTheBall.PRIZE, "house prize")
				else
					NetServer.fire(
						"Economy_Notice",
						player,
						"You won! Solo House Prizes are used up for this hour."
					)
				end
			end
			EconomyService.gameReward(player, "Stop the Ball", i == winner, m.solo)
		end
	end
	Log.info("Ball", `match over, winner {m.players[winner].name}`)
	task.delay(OVER_TIME, function()
		if match == m then
			stop()
		end
	end)
end

local function showResult(m: Match, round: StopTheBall.Round)
	local rank, lost = StopTheBall.result(round)
	for _, index in lost do
		m.players[index].out = m.number
	end
	m.rank = rank
	m.lost = lost
	local left = #rank - #lost
	if left <= 1 then
		finishMatch(m, rank[1].index)
		return
	end
	m.phase = "result"
	m.at = now()
	m.picked = false
	-- A knocked-out person picks the next twist (an AI player leaves it to the dealer).
	m.picker = nil
	if #m.twists > 1 then
		for _, index in lost do
			if not m.players[index].bot then
				m.picker = index
			end
		end
	end
	m.nextTwist = m.twists[1]
	broadcast()
	task.delay(RESULT_TIME, function()
		if match ~= m then
			return
		end
		if not humansHere(m) then
			stop()
			return
		end
		local twist: StopTheBall.Twist = m.nextTwist or "warm"
		local at = table.find(m.twists :: any, twist)
		if at then
			table.remove(m.twists, at)
		end
		startRound(m, twist)
	end)
end

startRound = function(m: Match, twist: StopTheBall.Twist)
	local alive = {}
	for i, p in m.players do
		if not p.out then
			table.insert(alive, i)
		end
	end
	m.number += 1
	local round = StopTheBall.newRound(StopTheBall.newParams(alive, m.number, twist, rng))
	m.round = round
	m.phase = "round"
	m.at = now() + StopTheBall.READY
	m.rank, m.lost, m.picker, m.nextTwist = nil, nil, nil, nil
	broadcast()
	for _, index in alive do
		if m.players[index].bot then
			planBot(m, index)
		end
	end
	-- Wait until every ball has been stopped (or the clock has run out and the last press
	-- could still be on its way), then work out when they all come to rest.
	task.spawn(function()
		local closes = m.at + StopTheBall.WINDOW + LAG_ALLOWANCE
		while match == m do
			local waiting = false
			for _, index in alive do
				waiting = waiting or not round.brakes[index]
			end
			if not waiting or now() >= closes then
				break
			end
			task.wait(0.1)
		end
		if match ~= m then
			return
		end
		StopTheBall.advance(round, math.huge)
		task.wait(math.max(0, m.at + round.doneTick * StopTheBall.TICK + SETTLE - now()))
		if match == m then
			showResult(m, round)
		end
	end)
end

export type Result = { ok: boolean, message: string? }

-- Starts a match with everyone at the table and up to `bots` AI players.
function StopTheBallService.begin(player: Player, bots: number): Result
	local list: { Entry } = {}
	local free = {}
	for seat = 1, SeatService.tableSeatCount() do
		local userId = SeatService.tableOccupant(seat)
		local person = if userId ~= 0 then Players:GetPlayerByUserId(userId) else nil
		if person and #list < StopTheBall.MAX_BALLS then
			table.insert(list, {
				id = person.UserId,
				name = person.DisplayName,
				bot = false,
				seat = seat,
				skill = 0.1,
				presses = 0,
			})
		elseif userId == 0 then
			table.insert(free, seat)
		end
	end
	local humans = #list
	local entry = Games.byId.StopTheBall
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
			skill = rng:NextNumber(BOT_SKILL[1], BOT_SKILL[2]),
			presses = 0,
		})
	end
	-- The balls go round in seat order.
	table.sort(list, function(a, b)
		return a.seat < b.seat
	end)
	if not TableGame.claim(NAME) then
		return { ok = false, message = "A game is already running at the table." }
	end
	local m: Match = {
		phase = "slam",
		at = now() + 0.3,
		players = list,
		number = 0,
		twists = table.clone(StopTheBall.LATER_TWISTS) :: any,
		picked = false,
		solo = humans == 1,
		left = {},
	}
	match = m
	Log.info("Ball", `{player.Name} started a match: {#list} balls, {humans} people`)
	broadcast()
	task.delay(0.3 + StopTheBall.SLAM_TIME, function()
		if match == m then
			startRound(m, "warm")
		end
	end)
	return { ok = true }
end

local function onPress(player: Player, number: number, tick: number)
	local m = match
	if not m or m.phase ~= "round" or m.number ~= number then
		return
	end
	for i, p in m.players do
		if p.id == player.UserId and not p.out then
			local current = math.floor((now() - m.at) / StopTheBall.TICK)
			local oldest = current - math.ceil(LAG_ALLOWANCE / StopTheBall.TICK)
			local counted = math.clamp(tick, math.max(0, oldest), math.max(0, current + 6))
			if current >= 0 and brake(m, i, counted) then
				p.presses += 1
			end
		end
	end
end

local function onPick(player: Player, twist: StopTheBall.Twist)
	local m = match
	local picker = m and m.picker and m.players[m.picker]
	if not (m and picker) or m.phase ~= "result" or m.picked or picker.id ~= player.UserId then
		return
	end
	if table.find(m.twists, twist) then
		m.nextTwist = twist
		m.picked = true
		broadcast()
	end
end

-- Keeps the balls matched to the people in the seats: leaving hands your ball to an AI
-- player, sitting down in an AI player's seat takes over its ball.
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
			p.id, p.name, p.bot, p.presses = person.UserId, person.DisplayName, false, 0
			changed = true
		elseif not person and not p.bot then
			p.id, p.name, p.bot = -100 - p.seat, TableGame.standInName(p.name), true
			changed = true
			planBot(m, i)
		end
	end
	if not changed then
		return
	end
	if humansHere(m) then
		broadcast()
	else
		Log.info("Ball", "only AI players left: match stopped")
		stop()
	end
end

-- Leave game: an AI player plays this person's ball on and they stay in their seat. With
-- only AI players left the match ends.
function StopTheBallService.leave(player: Player): Result
	local m = match
	local entry: Entry? = nil
	if m then
		for _, p in m.players do
			if p.id == player.UserId then
				entry = p
			end
		end
	end
	if not (m and entry) then
		return { ok = false, message = "You're not playing in this game." }
	end
	if m.phase == "over" then
		return { ok = false, message = "The game is already finishing." }
	end
	-- Knocked out: they finished their game, so they get what finishing gives.
	if entry.out and entry.presses > 0 then
		EconomyService.gameReward(player, "Stop the Ball", false, m.solo)
	end
	m.left[player.UserId] = true
	Log.info("Ball", `{player.Name} left the game`)
	onSeats()
	if match == m then
		TableGame.announceLeave(player)
	end
	return { ok = true }
end

function StopTheBallService.init()
	NetServer.on("Ball_Press", onPress)
	NetServer.on("Ball_Pick", onPick)
end

function StopTheBallService.start()
	local function watch(player: Player)
		player:GetAttributeChangedSignal("HR_Spot"):Connect(function()
			task.defer(onSeats)
		end)
		if match then
			NetServer.fire("Ball_State", player, view(match :: Match))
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

return StopTheBallService
