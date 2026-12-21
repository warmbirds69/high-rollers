--!strict
-- Called Bluff at the room's table (Shared/Games/CalledBluff). Server-authoritative:
-- the server deals, keeps every hand secret, runs the AI players and checks every move.
--
-- Anyone seated at the table can start a match when none is running. Everyone at the
-- table plays; empty table seats are filled with AI players (robot badge over the
-- seat, no avatar) up to at least MIN_PLAYERS. A human's turn lasts TURN_SECONDS; when
-- it runs out (or they leave) a careful AI move is made for them.
--
-- Rewards are fixed (Credits + XP via EconomyService): the same for everyone who
-- finishes, plus a win bonus. Solo matches (one human) only pay a few times a day.
--
-- Remotes: Bluff_Start / Bluff_Act (Functions), Bluff_State (each client's view:
-- public table + only their own hand), Bluff_Reveal (everyone, when a claim is called).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CalledBluff = require(ReplicatedStorage.Shared.Games.CalledBluff)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local EconomyService = require(script.Parent.Parent.Common.EconomyService)
local SeatService = require(script.Parent.SeatService)

local CalledBluffService = {}

local TURN_SECONDS = 25
local BOT_THINK = { 1.6, 3.2 }
local REVEAL_PAUSE = 5
local MIN_PLAYERS = CalledBluff.MIN_PLAYERS
local BOT_NAMES = { "Ace", "Vega", "Nova", "Rex", "Lux", "Juno", "Orion" }

type Match = {
	state: CalledBluff.State,
	styles: { [number]: CalledBluff.Style }, -- player index -> AI style
	deadline: number, -- os.time() when the current turn runs out
	token: number, -- changes every turn, so stale timers do nothing
	revealing: boolean,
	humans: { [number]: Player }, -- player index -> Player (while still here)
	solo: boolean, -- only one human at the start
	settled: { [number]: boolean }, -- humans already rewarded / released
	lastReveal: any?,
}

local match: Match? = nil
local rng = Random.new()

local function tableIndexOf(player: Player): number?
	local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	return if spot and spot.kind == "table" then spot.index else nil
end

local function view(m: Match, forIndex: number?): { [string]: any }
	local s = m.state
	local list = {}
	for i, p in s.players do
		list[i] = {
			id = p.id,
			name = p.name,
			bot = p.bot,
			seat = p.seat,
			lives = p.lives,
			cards = #p.hand,
		}
	end
	local claim = s.claim
	return {
		active = true,
		phase = s.phase,
		round = s.round,
		turn = s.turn,
		players = list,
		claim = if claim then { count = claim.count, rank = claim.rank, by = claim.by } else nil,
		cardsInPlay = CalledBluff.cardsInPlay(s),
		deadline = m.deadline,
		revealing = m.revealing,
		you = forIndex,
		hand = if forIndex then table.clone(s.players[forIndex].hand) else nil,
		winner = s.winner,
	}
end

local function indexOfPlayer(m: Match, player: Player): number?
	for i, human in m.humans do
		if human == player then
			return i
		end
	end
	return nil
end

local function broadcast()
	local m = match
	for _, player in Players:GetPlayers() do
		if m then
			NetServer.fire("Bluff_State", player, view(m, indexOfPlayer(m, player)))
		else
			NetServer.fire("Bluff_State", player, { active = false })
		end
	end
end

local schedule: () -> ()

-- A human is done with this match (out, forfeited, or it ended): free their seat and,
-- unless they forfeited, pay the fixed reward.
local function settle(m: Match, index: number, reward: boolean)
	if m.settled[index] then
		return
	end
	m.settled[index] = true
	local player = m.humans[index]
	if player and player.Parent then
		player:SetAttribute("HR_InMatch", nil)
		if reward then
			EconomyService.gameReward(player, "Called Bluff", index == m.state.winner, m.solo)
		end
	end
end

local function finish(m: Match)
	local s = m.state
	for i in m.humans do
		settle(m, i, true)
	end
	local winner = s.winner and s.players[s.winner]
	Log.info("Bluff", `match over, winner {if winner then winner.name else "?"}`)
	task.delay(8, function()
		if match == m then
			match = nil
			broadcast()
		end
	end)
end

-- True while any human in the match still has chips (otherwise there's nobody to
-- play for and the match ends instead of running on between AI players).
local function humansLeft(m: Match): boolean
	for i, player in m.humans do
		if player.Parent and not m.settled[i] and CalledBluff.alive(m.state, i) then
			return true
		end
	end
	return false
end

local function stopEarly(m: Match)
	m.state.phase = "over"
	m.state.winner = nil
	m.token += 1
	finish(m)
	broadcast()
end

local function act(m: Match, action: CalledBluff.Action): string?
	local s = m.state
	local problem = CalledBluff.check(s, action)
	if problem then
		return problem
	end
	local reveal = CalledBluff.apply(s, action, rng)
	m.token += 1
	if reveal then
		local names = {}
		for i, p in s.players do
			names[i] = p.name
		end
		m.revealing = true
		m.lastReveal = reveal
		NetServer.fireAll("Bluff_Reveal", {
			claim = { count = reveal.claim.count, rank = reveal.claim.rank, by = reveal.claim.by },
			caller = reveal.caller,
			actual = reveal.actual,
			loser = reveal.loser,
			taker = reveal.taker,
			hands = reveal.hands,
			eliminated = reveal.eliminated,
			seats = (function()
				local seats = {}
				for i, p in s.players do
					seats[i] = p.seat
				end
				return seats
			end)(),
			names = names,
		})
		broadcast()
		local token = m.token
		task.delay(REVEAL_PAUSE, function()
			if match ~= m or m.token ~= token then
				return
			end
			m.revealing = false
			-- Humans knocked out are done: seat freed, reward paid.
			for i in m.humans do
				if not CalledBluff.alive(s, i) then
					settle(m, i, true)
				end
			end
			if s.phase == "over" then
				broadcast()
				finish(m)
			elseif not humansLeft(m) then
				stopEarly(m)
			else
				schedule()
			end
		end)
	else
		schedule()
	end
	return nil
end

-- Starts the timer for whoever's turn it is (AI think time, or the human turn clock).
schedule = function()
	local m = match
	if not m or m.state.phase ~= "claim" then
		return
	end
	local s = m.state
	local turn = s.turn
	local human = m.humans[turn]
	local isBot = s.players[turn].bot or not (human and human.Parent)
	local wait = if isBot then rng:NextNumber(BOT_THINK[1], BOT_THINK[2]) else TURN_SECONDS
	m.deadline = os.time() + math.ceil(wait)
	local token = m.token
	broadcast()
	task.delay(wait, function()
		if match ~= m or m.token ~= token or m.revealing then
			return
		end
		local style: CalledBluff.Style = m.styles[turn] or "careful"
		act(m, CalledBluff.decide(s, turn, style, rng))
	end)
end

type Result = { ok: boolean, message: string? }

local function start(player: Player): Result
	if match then
		return { ok = false, message = "A match is already running at the table." }
	end
	local mySeat = tableIndexOf(player)
	if not mySeat then
		return { ok = false, message = "Join the table to start a match." }
	end
	local list: { CalledBluff.Player } = {}
	local humans: { Player } = {}
	local taken: { [number]: boolean } = {}
	for _, other in Players:GetPlayers() do
		local seat = tableIndexOf(other)
		if seat and #list < CalledBluff.MAX_PLAYERS then
			taken[seat] = true
			table.insert(list, {
				id = other.UserId,
				name = other.DisplayName,
				bot = false,
				seat = seat,
				lives = 0,
				hand = {},
			})
			table.insert(humans, other)
		end
	end
	-- Fill empty table seats with AI players, spread around the table.
	local free = {}
	for index = 1, SeatService.tableSeatCount() do
		if not taken[index] and SeatService.tableOccupant(index) == 0 then
			table.insert(free, index)
		end
	end
	local need = math.max(0, MIN_PLAYERS + (if #list == 1 then 1 else 0) - #list)
	local styles: { [number]: CalledBluff.Style } = {}
	local botIds = {}
	local count = math.min(need, #free)
	local picks = {}
	for b = 1, count do
		-- Spread the AI seats evenly over the free seats.
		local pick = free[math.floor((b - 0.5) * #free / count) + 1]
		if pick and not table.find(picks, pick) then
			table.insert(picks, pick)
		end
	end
	for b, pick in picks do
		table.insert(list, {
			id = -b,
			name = BOT_NAMES[b] or `Bot {b}`,
			bot = true,
			seat = pick,
			lives = 0,
			hand = {},
		})
		table.insert(botIds, #list)
	end
	if #list < MIN_PLAYERS then
		return { ok = false, message = "Not enough free seats for the AI players." }
	end
	-- Play goes round the table in seat order.
	table.sort(list, function(a, b)
		return a.seat < b.seat
	end)
	local humanByIndex: { [number]: Player } = {}
	for i, p in list do
		if p.bot then
			styles[i] = CalledBluff.STYLES[((-p.id - 1) % #CalledBluff.STYLES) + 1]
		else
			for _, h in humans do
				if h.UserId == p.id then
					humanByIndex[i] = h
				end
			end
		end
	end
	local first = 1
	for i, p in list do
		if p.id == player.UserId then
			first = i
		end
	end
	local humanCount = 0
	for _, h in humanByIndex do
		humanCount += 1
		h:SetAttribute("HR_InMatch", true)
	end
	match = {
		state = CalledBluff.newMatch(list, first, rng),
		styles = styles,
		deadline = 0,
		token = 0,
		revealing = false,
		humans = humanByIndex,
		solo = humanCount <= 1,
		settled = {},
	}
	Log.info("Bluff", `{player.Name} started a match: {#list} players ({#botIds} AI)`)
	schedule()
	return { ok = true }
end

local function onAct(player: Player, request: { kind: string, count: number?, rank: number? }): Result
	local m = match
	if not m then
		return { ok = false, message = "No match is running." }
	end
	local index = indexOfPlayer(m, player)
	if not index then
		return { ok = false, message = "You're not playing in this match." }
	end
	if m.revealing or m.state.turn ~= index then
		return { ok = false, message = "It isn't your turn." }
	end
	local action: CalledBluff.Action
	if request.kind == "call" then
		action = { kind = "call" }
	else
		action =
			{ kind = "raise", count = math.floor(request.count or 0), rank = math.floor(request.rank or 0) }
	end
	local problem = act(m, action)
	if problem then
		return { ok = false, message = problem }
	end
	return { ok = true }
end

-- Give up: your chips leave the table, you're free to leave your seat, no reward.
local function onForfeit(player: Player): Result
	local m = match
	local index = m and indexOfPlayer(m, player)
	if not (m and index) or m.settled[index] then
		return { ok = false, message = "You're not playing in this match." }
	end
	if m.revealing then
		return { ok = false, message = "Wait for the cards to go down." }
	end
	local over = CalledBluff.forfeit(m.state, index, rng)
	settle(m, index, false)
	m.token += 1
	Log.info("Bluff", `{player.Name} forfeited`)
	if over then
		broadcast()
		finish(m)
	elseif not humansLeft(m) then
		stopEarly(m)
	else
		schedule()
	end
	return { ok = true }
end

function CalledBluffService.init()
	NetServer.handle("Bluff_Start", start)
	NetServer.handle("Bluff_Act", onAct)
	NetServer.handle("Bluff_Forfeit", onForfeit)
end

function CalledBluffService.start()
	Players.PlayerAdded:Connect(function(player)
		local m = match
		NetServer.fire("Bluff_State", player, if m then view(m, nil) else { active = false })
	end)
	Players.PlayerRemoving:Connect(function(player)
		local m = match
		local index = m and indexOfPlayer(m, player)
		if m and index then
			-- Their seat plays on as a careful AI so the match can finish.
			m.settled[index] = true
			m.humans[index] = nil
			m.state.players[index].bot = true
			m.styles[index] = "careful"
			if not humansLeft(m) then
				stopEarly(m)
			elseif m.state.turn == index and not m.revealing then
				m.token += 1
				schedule()
			end
		end
	end)
end

return CalledBluffService
