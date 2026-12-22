--!strict
-- Hot Streak at the room's table (Shared/Games/HotStreak). Server-authoritative: the
-- server deals, keeps every hand secret, runs the AI players, checks every move and
-- keeps each player's streak, chips and score. Chips exist only inside the match and
-- are gone when it ends (never saved, never Table Chips, never Credits).
--
-- Anyone seated at the table can start a match when the table is free. Everyone at the
-- table plays; empty seats are filled with AI players (robot badge) up to MIN_PLAYERS
-- (one more when you play alone). Each move carries the turn id it was made for, so a
-- double click or a late click does nothing. A human's turn lasts TURN_SECONDS; when it
-- runs out the AI moves for them. Leaving or tagging out hands the spot to an AI player
-- (same cards, chips, streak and score); anyone at the table can tag in for an AI spot.
--
-- Rewards are fixed (Credits + XP via EconomyService), the same as Called Bluff.
--
-- Remotes: Streak_Start / Streak_Act / Streak_TagOut / Streak_TagIn (Functions),
-- Streak_State (each client's view), Streak_Played (everyone: one move, for the show).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HotStreak = require(ReplicatedStorage.Shared.Games.HotStreak)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local EconomyService = require(script.Parent.Parent.Common.EconomyService)
local SeatService = require(script.Parent.SeatService)
local TableGame = require(script.Parent.TableGame)

local HotStreakService = {}

local GAME = "Hot Streak"
local TURN_SECONDS = 20
local BOT_THINK = { 1.2, 2.4 }
local PLAY_PAUSE = 1.1 -- lets the cards land and the score count before the next turn
local ROUND_PAUSE = 7 -- the round results screen
local MIN_MOVES_FOR_REWARD = 2
local BOT_NAMES = { "Ace", "Vega", "Nova", "Rex", "Lux", "Juno", "Orion" }

type Match = {
	state: HotStreak.State,
	deadline: number,
	token: number, -- the turn id: changes on every move
	busy: boolean, -- a move's show or a round break is playing
	humans: { [number]: Player },
	solo: boolean,
	moves: { [number]: number },
	settled: { [number]: boolean },
}

local match: Match? = nil
local rng = Random.new()

local function tableIndexOf(player: Player): number?
	local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	return if spot and spot.kind == "table" then spot.index else nil
end

-- Your modifiers by card id as strings (remote tables can't have sparse number keys).
local function modsView(p: HotStreak.Player): { [string]: string }
	local out: { [string]: string } = {}
	for card, mod in p.mods or {} :: { [number]: string } do
		out[tostring(card)] = mod
	end
	return out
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
			cards = #p.hand,
			score = p.score,
			chips = p.chips,
			streak = p.streak,
			best = p.best,
			roundWins = p.roundWins,
		}
	end
	return {
		active = true,
		phase = s.phase,
		round = s.round,
		rounds = HotStreak.ROUNDS,
		turn = s.turn,
		turnId = m.token,
		top = HotStreak.top(s),
		pile = { table.unpack(s.discard, math.max(1, #s.discard - 5)) },
		suit = s.suit,
		deck = #s.deck,
		players = list,
		deadline = m.deadline,
		busy = m.busy,
		you = forIndex,
		hand = if forIndex then table.clone(s.players[forIndex].hand) else nil,
		mods = if forIndex then modsView(s.players[forIndex]) else nil,
		roundWinner = s.roundWinner,
		roundResults = s.roundResults,
		tiebreak = s.tiebreak,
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
			NetServer.fire("Streak_State", player, view(m, indexOfPlayer(m, player)))
		else
			NetServer.fire("Streak_State", player, { active = false })
		end
	end
end

local schedule: () -> ()

-- Spends the chips and rolls (the server's own random source), then tells everyone.
local function doForge(m: Match, index: number, card: number, chips: number): (string?, string?)
	local problem = HotStreak.checkForge(m.state, index, card, chips)
	if problem then
		return nil, problem
	end
	local mod = HotStreak.forge(m.state, index, card, chips, rng:NextNumber())
	local p = m.state.players[index]
	Log.info("Streak", `{p.name} forged {HotStreak.label(card)} with {chips} chips: {mod}`)
	NetServer.fireAll("Streak_Forged", {
		by = index,
		seat = p.seat,
		name = p.name,
		chips = chips,
		mod = mod,
	})
	broadcast()
	return mod, nil
end

local function settle(m: Match, index: number, reward: boolean)
	if m.settled[index] then
		return
	end
	m.settled[index] = true
	local player = m.humans[index]
	if player and player.Parent then
		player:SetAttribute("HR_InMatch", nil)
		if reward and (m.moves[index] or 0) >= MIN_MOVES_FOR_REWARD then
			EconomyService.gameReward(player, GAME, index == m.state.winner, m.solo)
		end
	end
end

local function finish(m: Match)
	for i in m.humans do
		settle(m, i, true)
	end
	local s = m.state
	local winner = s.winner and s.players[s.winner]
	Log.info("Streak", `match over, winner {if winner then winner.name else "?"}`)
	task.delay(8, function()
		if match == m then
			match = nil
			TableGame.release(GAME)
			broadcast()
		end
	end)
end

local function humansLeft(m: Match): boolean
	for i, player in m.humans do
		if player.Parent and not m.settled[i] then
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

local function act(m: Match, index: number, action: HotStreak.Action): string?
	local s = m.state
	local problem = HotStreak.check(s, index, action)
	if problem then
		return problem
	end
	local result = HotStreak.apply(s, index, action, rng)
	m.token += 1
	m.busy = true
	NetServer.fireAll("Streak_Played", {
		kind = result.kind,
		by = result.by,
		seat = s.players[index].seat,
		name = s.players[index].name,
		cards = result.cards,
		suit = result.suit,
		base = result.base,
		mult = result.mult,
		score = result.score,
		chips = result.chips,
		streak = result.streak,
		wentOut = result.wentOut,
		mods = result.mods,
		combo = result.combo,
		roundResults = result.roundResults,
		roundOver = result.roundOver,
		matchOver = result.matchOver,
	})
	broadcast()
	local token = m.token
	local pause = if result.roundOver then ROUND_PAUSE elseif result.kind == "play" then PLAY_PAUSE else 0.4
	task.delay(pause, function()
		if match ~= m or m.token ~= token then
			return
		end
		m.busy = false
		if s.phase == "over" then
			broadcast()
			finish(m)
		elseif not humansLeft(m) then
			stopEarly(m)
		else
			if s.phase == "roundEnd" then
				HotStreak.nextRound(s, rng)
				m.token += 1
			end
			schedule()
		end
	end)
	return nil
end

schedule = function()
	local m = match
	if not m or m.state.phase ~= "play" then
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
		if match ~= m or m.token ~= token or m.busy then
			return
		end
		local action = HotStreak.decide(s, turn)
		-- AI players forge the card they're about to play now and then.
		local p = s.players[turn]
		if isBot and action.kind == "play" and action.cards and p.chips >= 5 and rng:NextNumber() < 0.5 then
			doForge(m, turn, action.cards[1], math.min(p.chips, HotStreak.FORGE_MAX))
		end
		act(m, turn, action)
	end)
end

type Result = { ok: boolean, message: string? }

local function start(player: Player): Result
	if match then
		return { ok = false, message = "A Hot Streak match is already running." }
	end
	if not tableIndexOf(player) then
		return { ok = false, message = "Join the table to start a match." }
	end
	local list: { HotStreak.Player } = {}
	local humans: { Player } = {}
	local taken: { [number]: boolean } = {}
	for _, other in Players:GetPlayers() do
		local seat = tableIndexOf(other)
		if seat and #list < HotStreak.MAX_PLAYERS then
			taken[seat] = true
			table.insert(list, {
				id = other.UserId,
				name = other.DisplayName,
				bot = false,
				seat = seat,
				hand = {},
				score = 0,
				chips = 0,
				streak = 0,
				best = 0,
				plays = 0,
				roundWins = 0,
			})
			table.insert(humans, other)
		end
	end
	local free = {}
	for index = 1, SeatService.tableSeatCount() do
		if not taken[index] and SeatService.tableOccupant(index) == 0 and index ~= SeatService.hostSeat() then
			table.insert(free, index)
		end
	end
	local need = math.max(0, HotStreak.MIN_PLAYERS + (if #list == 1 then 1 else 0) - #list)
	local count = math.min(need, #free)
	local picks = {}
	for b = 1, count do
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
			hand = {},
			score = 0,
			chips = 0,
			streak = 0,
			best = 0,
			plays = 0,
			roundWins = 0,
		})
	end
	if #list < HotStreak.MIN_PLAYERS then
		return { ok = false, message = "Not enough free seats for the AI players." }
	end
	if not TableGame.claim(GAME) then
		return { ok = false, message = `{TableGame.current()} is being played at the table.` }
	end
	table.sort(list, function(a, b)
		return a.seat < b.seat
	end)
	local humanByIndex: { [number]: Player } = {}
	local first = 1
	for i, p in list do
		for _, h in humans do
			if h.UserId == p.id then
				humanByIndex[i] = h
			end
		end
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
		state = HotStreak.newMatch(list, first, rng),
		deadline = 0,
		token = 1,
		busy = false,
		humans = humanByIndex,
		solo = humanCount <= 1,
		moves = {},
		settled = {},
	}
	Log.info("Streak", `{player.Name} started a match: {#list} players ({#picks} AI)`)
	schedule()
	return { ok = true }
end

local function onAct(
	player: Player,
	request: { kind: string, cards: { number }?, suit: number?, turn: number }
): Result
	local m = match
	if not m then
		return { ok = false, message = "No match is running." }
	end
	local index = indexOfPlayer(m, player)
	if not index then
		return { ok = false, message = "You're not playing in this match." }
	end
	if m.busy or m.state.turn ~= index or request.turn ~= m.token then
		return { ok = false, message = "It isn't your turn." }
	end
	local action: HotStreak.Action = { kind = request.kind, cards = request.cards, suit = request.suit }
	local problem = act(m, index, action)
	if problem then
		return { ok = false, message = problem }
	end
	m.moves[index] = (m.moves[index] or 0) + 1
	return { ok = true }
end

type ForgeResult = { ok: boolean, message: string?, mod: string?, odds: number? }

local function onForge(player: Player, request: { card: number, chips: number }): ForgeResult
	local m = match
	local index = m and indexOfPlayer(m, player)
	if not (m and index) then
		return { ok = false, message = "You're not playing in this match." }
	end
	local odds = HotStreak.forgeOdds(request.chips).holo
	local mod, problem = doForge(m, index, request.card, request.chips)
	if not mod then
		return { ok = false, message = problem }
	end
	return { ok = true, mod = mod, odds = odds }
end

local function handToBot(m: Match, index: number)
	local p = m.state.players[index]
	m.settled[index] = true
	m.humans[index] = nil
	p.bot = true
	p.id = -100 - index
	p.name = BOT_NAMES[((index - 1) % #BOT_NAMES) + 1]
	if not humansLeft(m) then
		stopEarly(m)
	elseif m.state.turn == index and not m.busy then
		m.token += 1
		schedule()
	else
		broadcast()
	end
end

local function onTagOut(player: Player): Result
	local m = match
	local index = m and indexOfPlayer(m, player)
	if not (m and index) or m.settled[index] then
		return { ok = false, message = "You're not playing in this match." }
	end
	player:SetAttribute("HR_InMatch", nil)
	handToBot(m, index)
	SeatService.place(player, "audience", nil)
	Log.info("Streak", `{player.Name} tagged out`)
	return { ok = true }
end

local function onTagIn(player: Player): Result
	local m = match
	if not m or m.state.phase == "over" then
		return { ok = false, message = "No match to join right now." }
	end
	if indexOfPlayer(m, player) then
		return { ok = false, message = "You're already playing." }
	end
	local mySeat = tableIndexOf(player)
	if not mySeat then
		return { ok = false, message = "Join the table to tag in." }
	end
	local pick = nil
	for i, p in m.state.players do
		if p.bot and not m.humans[i] and (p.seat == mySeat or not pick) then
			pick = i
		end
	end
	if not pick then
		return { ok = false, message = "There's no AI seat to take over." }
	end
	local spot = m.state.players[pick]
	if spot.seat ~= mySeat and not SeatService.place(player, "table", spot.seat) then
		return { ok = false, message = "Couldn't move you to that seat." }
	end
	spot.bot = false
	spot.id = player.UserId
	spot.name = player.DisplayName
	m.humans[pick] = player
	m.settled[pick] = nil
	m.moves[pick] = 0
	player:SetAttribute("HR_InMatch", true)
	Log.info("Streak", `{player.Name} tagged in at seat {spot.seat}`)
	if m.state.turn == pick and not m.busy then
		m.token += 1
		schedule()
	else
		broadcast()
	end
	return { ok = true }
end

function HotStreakService.init()
	NetServer.handle("Streak_Start", start)
	NetServer.handle("Streak_Act", onAct)
	NetServer.handle("Streak_Forge", onForge)
	NetServer.handle("Streak_TagOut", onTagOut)
	NetServer.handle("Streak_TagIn", onTagIn)
end

function HotStreakService.start()
	Players.PlayerAdded:Connect(function(player)
		local m = match
		NetServer.fire("Streak_State", player, if m then view(m, nil) else { active = false })
	end)
	Players.PlayerRemoving:Connect(function(player)
		local m = match
		local index = m and indexOfPlayer(m, player)
		if m and index then
			handToBot(m, index)
		end
	end)
end

return HotStreakService
