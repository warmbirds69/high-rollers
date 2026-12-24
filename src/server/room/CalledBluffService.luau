--!strict
-- Called Bluff at the room's table (Shared/Games/CalledBluff). Server-authoritative:
-- the server deals, keeps every hand secret, runs the AI players and checks every move.
--
-- The game picker starts it (GameService: host and mods). Everyone at the
-- table plays; empty table seats are filled with AI players (robot badge over the
-- seat, no avatar) up to at least MIN_PLAYERS. A human's turn lasts TURN_SECONDS; when
-- it runs out (or they leave) a careful AI move is made for them.
--
-- Rewards are fixed (Credits + XP via EconomyService): the same for everyone who
-- finishes, plus a win bonus. Solo matches (one human) only pay a few times a day.
--
-- Everyone plays with START_CHIPS red match chips that only exist in the match (never
-- their own Table Chips). The House Prize is put up by the house (nobody pays in): it
-- grows every round and the last player standing gets it as Table Chips. Solo matches
-- pay it a few times an hour (TableGame.takeSoloPrize).
--
-- Remotes: Bluff_Act (Function), Bluff_State (each client's view:
-- public table + only their own hand), Bluff_Reveal (everyone, when a claim is called),
-- Bluff_Prize (everyone, when the prize goes to the winner).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CalledBluff = require(ReplicatedStorage.Shared.Games.CalledBluff)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local EconomyService = require(script.Parent.Parent.Common.EconomyService)
local SeatService = require(script.Parent.SeatService)
local ChipService = require(script.Parent.ChipService)
local TableBots = require(script.Parent.TableBots)
local TableGame = require(script.Parent.TableGame)

local CalledBluffService = {}

local TURN_SECONDS = 10
local BOT_THINK = { 2.0, 3.5 } -- long enough to follow, and to get a word in
local REVEAL_PAUSE = 5
local MIN_PLAYERS = CalledBluff.MIN_PLAYERS
local MIN_MOVES_FOR_REWARD = 2
local BOT_NAMES = { "Ace", "Vega", "Nova", "Rex", "Lux", "Juno", "Orion" }
local matchesWon = 0 -- whole matches won at this table (the House Prize grows with it)

type Match = {
	state: CalledBluff.State,
	styles: { [number]: CalledBluff.Style }, -- player index -> AI style
	deadline: number, -- os.time() when the current turn runs out
	token: number, -- changes every turn, so stale timers do nothing
	revealing: boolean,
	humans: { [number]: Player }, -- player index -> Player (while still here)
	solo: boolean, -- only one human at the start
	moves: { [number]: number }, -- moves each human made in their current spot
	settled: { [number]: boolean }, -- humans already rewarded / released
	lastReveal: any?,
	deal: { start: number, shuffle: boolean, first: number }?, -- the dealer's latest deal
	dealing: boolean, -- cards are still landing (no moves yet)
	handsHidden: boolean, -- the next hands are dealt in the rules but not yet by the dealer
	prize: number, -- this match's House Prize (Table Chips)
	startedAt: number, -- os.clock() when it began (CalledBluff.TIME_LIMIT)
	endsAt: number, -- server time of the hard stop, for the HUD
	lucky: boolean, -- a lucky match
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
			cards = if m.handsHidden then 0 else #p.hand,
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
		hand = if forIndex and not m.handsHidden then table.clone(s.players[forIndex].hand) else nil,
		winner = s.winner,
		winners = s.winners,
		rounds = CalledBluff.roundsFor(#s.players),
		loss = CalledBluff.lossFor(s.round, CalledBluff.roundsFor(#s.players)), -- stacks a lost call costs now
		endsAt = m.endsAt,
		deal = m.deal,
		dealing = m.dealing,
		chipValue = CalledBluff.CHIP_VALUE,
		prize = m.prize,
		lucky = m.lucky,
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
	-- The AI players sit at the table as real characters.
	local bots = {}
	if m then
		for _, p in m.state.players do
			if p.bot then
				table.insert(bots, { seat = p.seat, name = p.name })
			end
		end
	end
	TableBots.sync(bots, true)
	for _, player in Players:GetPlayers() do
		if m then
			NetServer.fire("Bluff_State", player, view(m, indexOfPlayer(m, player)))
		else
			NetServer.fire("Bluff_State", player, { active = false })
		end
	end
end

local schedule: () -> ()

-- The dealer deals the new hands (shuffling first at the start of a match). Everyone
-- sees it from the same server time; the first turn starts once the last card lands.
local function deal(m: Match, shuffle: boolean)
	local s = m.state
	local count = 0
	for _, p in s.players do
		count += #p.hand
	end
	m.handsHidden = false
	-- At the start of a match he first pushes the House Prize in, then shuffles.
	local lead = 0.4 + (if shuffle then CalledBluff.PUSH_TIME else 0)
	m.deal = { start = workspace:GetServerTimeNow() + lead, shuffle = shuffle, first = s.turn }
	m.dealing = true
	m.token += 1
	local token = m.token
	broadcast()
	task.delay(lead + CalledBluff.dealTime(count, shuffle), function()
		if match ~= m or m.token ~= token then
			return
		end
		m.dealing = false
		schedule()
	end)
end

-- The last player standing gets the House Prize (Table Chips, from the house) and
-- keeps the match chips they won, added to their own chips. The prize grows for the
-- next match.
-- Tied leaders (game ended on chips) share the prize equally, rounded down to whole
-- stacks of chips.
local function payPrize(m: Match, index: number, share: number)
	local p = m.state.players[index]
	local player = m.humans[index]
	local kept = CalledBluff.chipsOf(p.lives)
	local amount = math.floor(m.prize / share / CalledBluff.CHIP_VALUE) * CalledBluff.CHIP_VALUE
	local paid = false
	if player and player.Parent and (m.moves[index] or 0) >= MIN_MOVES_FOR_REWARD then
		if not m.solo or TableGame.takeSoloPrize(player) then
			ChipService.give(player, amount + kept, "house prize + match chips")
			paid = true
		end
	end
	NetServer.fireAll("Bluff_Prize", {
		seat = p.seat,
		amount = amount,
		kept = kept,
		name = p.name,
		paid = paid,
		solo = m.solo,
		bot = p.bot,
		shared = share > 1,
	})
end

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
		-- Tagging in at the very end doesn't earn a reward: play a few moves first.
		if reward and (m.moves[index] or 0) >= MIN_MOVES_FOR_REWARD then
			EconomyService.gameReward(
				player,
				"Called Bluff",
				table.find(m.state.winners or {}, index) ~= nil,
				m.solo
			)
		end
	end
end

local function finish(m: Match)
	local s = m.state
	local winners: { number } = s.winners or (if s.winner then { s.winner :: number } else {})
	for _, index in winners do
		payPrize(m, index, #winners)
	end
	if #winners > 0 then
		matchesWon += 1
	end
	for i in m.humans do
		settle(m, i, true)
	end
	local winner = s.winner and s.players[s.winner]
	Log.info("Bluff", `match over, winner {if winner then winner.name else "?"}`)
	task.delay(8, function()
		if match == m then
			match = nil
			broadcast()
			TableGame.release("CalledBluff")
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
	m.state.winners = nil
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
		m.handsHidden = s.phase ~= "over" -- the dealer deals the new hands after the reveal
		NetServer.fireAll("Bluff_Reveal", {
			claim = { count = reveal.claim.count, rank = reveal.claim.rank, by = reveal.claim.by },
			caller = reveal.caller,
			actual = reveal.actual,
			loser = reveal.loser,
			taker = reveal.taker,
			lost = reveal.lost,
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
			if s.phase ~= "over" and os.clock() - m.startedAt >= CalledBluff.TIME_LIMIT - 60 then
				-- Out of time (a new round wouldn't fit): the chips decide.
				CalledBluff.endOnChips(s)
			end
			if s.phase == "over" then
				broadcast()
				finish(m)
			elseif not humansLeft(m) then
				stopEarly(m)
			else
				deal(m, false)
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
	if not m or m.state.phase ~= "claim" or m.dealing then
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

-- Starts a match with everyone at the table. Whoever picked the game goes first if they
-- are playing.
function CalledBluffService.begin(player: Player): Result
	if match then
		return { ok = false, message = "A match is already running at the table." }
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
	if #humans == 0 then
		return { ok = false, message = "Someone needs to sit at the table first." }
	end
	-- Fill empty table seats with AI players, spread around the table.
	local free = {}
	for index = 1, SeatService.tableSeatCount() do
		if not taken[index] and SeatService.tableOccupant(index) == 0 and index ~= SeatService.hostSeat() then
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
	if not TableGame.claim("CalledBluff") then
		return { ok = false, message = "A game is already running at the table." }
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
	local lucky = rng:NextNumber() < CalledBluff.LUCKY_CHANCE
	match = {
		state = CalledBluff.newMatch(list, first, rng),
		styles = styles,
		deadline = 0,
		token = 0,
		revealing = false,
		humans = humanByIndex,
		solo = humanCount <= 1,
		settled = {},
		moves = {},
		dealing = true,
		handsHidden = false,
		prize = CalledBluff.prizeFor(matchesWon, lucky),
		lucky = lucky,
		startedAt = os.clock(),
		endsAt = workspace:GetServerTimeNow() + CalledBluff.TIME_LIMIT,
	}
	-- Hard stop: no game runs past TIME_LIMIT, even mid-round.
	local started = match
	task.delay(CalledBluff.TIME_LIMIT, function()
		local m = match
		if m ~= started or not m or m.state.phase ~= "claim" then
			return
		end
		Log.info("Bluff", "time's up: the chips decide")
		CalledBluff.endOnChips(m.state)
		m.token += 1
		m.revealing = false
		m.dealing = false
		broadcast()
		finish(m)
	end)

	Log.info("Bluff", `{player.Name} started a match: {#list} players ({#botIds} AI)`)
	deal(match :: any, true)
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
	if m.revealing or m.dealing or m.state.turn ~= index then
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
	m.moves[index] = (m.moves[index] or 0) + 1
	return { ok = true }
end

-- An AI player takes over spot `index` (the human tagged out or left): same chips,
-- same cards. The match ends if no human is left in it.
local function handToBot(m: Match, index: number)
	local p = m.state.players[index]
	m.settled[index] = true
	m.humans[index] = nil
	p.bot = true
	p.id = -100 - index
	-- A name nobody at the table has (two "Vega"s was confusing).
	local used = {}
	for _, other in m.state.players do
		used[other.name] = true
	end
	p.name = BOT_NAMES[((index - 1) % #BOT_NAMES) + 1]
	for k = 0, #BOT_NAMES - 1 do
		local name = BOT_NAMES[((index - 1 + k) % #BOT_NAMES) + 1]
		if not used[name] then
			p.name = name
			break
		end
	end
	m.styles[index] = "careful"
	if not humansLeft(m) then
		stopEarly(m)
	elseif m.state.turn == index and not m.revealing then
		m.token += 1
		schedule()
	else
		broadcast()
	end
end

-- Tag out: an AI player keeps your spot going and you go to the audience. No reward.
local function onTagOut(player: Player): Result
	local m = match
	local index = m and indexOfPlayer(m, player)
	if not (m and index) or m.settled[index] then
		return { ok = false, message = "You're not playing in this match." }
	end
	player:SetAttribute("HR_InMatch", nil)
	handToBot(m, index)
	SeatService.place(player, "audience", nil)
	Log.info("Bluff", `{player.Name} tagged out`)
	return { ok = true }
end

-- Tag in: take over an AI player's spot mid-match (their chips and cards). You move
-- into their seat. Anyone at the table who isn't playing can tag in.
local function onTagIn(player: Player): Result
	local m = match
	if not m or m.state.phase ~= "claim" then
		return { ok = false, message = "No match to join right now." }
	end
	if indexOfPlayer(m, player) then
		return { ok = false, message = "You're already playing." }
	end
	if not tableIndexOf(player) then
		return { ok = false, message = "Join the table to tag in." }
	end
	if m.revealing then
		return { ok = false, message = "Wait for the cards to go down." }
	end
	local mySeat = tableIndexOf(player)
	local pick = nil
	for i, p in m.state.players do
		if p.bot and p.lives > 0 and not m.humans[i] then
			if p.seat == mySeat or not pick then
				pick = i
			end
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
	m.styles[pick] = nil
	player:SetAttribute("HR_InMatch", true)
	Log.info("Bluff", `{player.Name} tagged in at seat {spot.seat}`)
	if m.state.turn == pick then
		m.token += 1
		schedule() -- restart the turn clock for a human
	else
		broadcast()
	end
	return { ok = true }
end

function CalledBluffService.init()
	NetServer.handle("Bluff_Act", onAct)
	NetServer.handle("Bluff_TagOut", onTagOut)
	NetServer.handle("Bluff_TagIn", onTagIn)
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
			-- Their spot plays on as an AI player; someone else can tag in.
			handToBot(m, index)
		end
	end)
end

return CalledBluffService
