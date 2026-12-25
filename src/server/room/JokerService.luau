--!strict
-- Runs Don't Get the Joker at the room's table (rules: Shared/Games/Joker; the clock and the
-- players: TableMatch). Players take turns: one pulls a card from the next, who may push a
-- card up or shuffle meanwhile. Whoever takes too long gets a card at random.
--
-- Remotes: Joker_State (to everyone; `mine` is only in your own), Joker_Act (from players).
-- Nobody is ever sent another player's cards, and a card that makes no pair always takes as
-- long to move, whatever it is.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Joker = require(ReplicatedStorage.Shared.Games.Joker)
local TableMatch = require(script.Parent.TableMatch)
local TablePlayers = require(script.Parent.TablePlayers)

local LAG_ALLOWANCE = 0.4 -- a pull may arrive this late
local BOT_PUSHES = { 0.3, 0.9 } -- seconds before an AI player pushes a card up
local BOT_PULLS = { 1.1, 1.9 } -- before it takes one from another AI player
local BOT_PULLS_FROM_PERSON = { 3, 5 } -- leaves them time to push a card up
local BOT_CALLS = 0.07 -- how often an AI player points at someone in a turn

local rng: any = Random.new()
local host: any = nil
local pulled: { to: number, from: number, card: number }? = nil -- only those two are sent it

local function now(): number
	return workspace:GetServerTimeNow()
end

local function anySlot(play: Joker.Match): number
	return rng:NextInteger(1, #play.players[play.from].hand)
end

local nextPull: (TableMatch.Match) -> ()

local function onLastCard(m: TableMatch.Match)
	local stuck, lost, right = Joker.settle(m.play)
	m.flip = nil
	m.show = { stuck = stuck, lost = lost, right = right }
	host.enter(m, "joker")
	host.after(m, Joker.JOKER_TIME + (if #right > 0 then Joker.CALLS_TIME else 0), host.endRound)
end

local function pull(m: TableMatch.Match, slot: number)
	local move = Joker.pull(m.play, slot, rng)
	pulled = { to = move.to, from = move.from, card = move.card }
	m.flip =
		{ to = move.to, from = move.from, slot = slot, pair = move.pair, won = move.won, outs = move.outs }
	host.enter(m, "show")
	host.after(
		m,
		(if move.pair then Joker.PAIR_TIME else Joker.SHOW_TIME)
			+ (if #move.outs > 0 then Joker.OUT_TIME else 0),
		if move.over then onLastCard else nextPull
	)
end

-- AI players who think they know point at someone.
local function botCalls(m: TableMatch.Match)
	for i, p in m.players do
		if p.bot and Joker.mayCall(m.play, i) and rng:NextNumber() < BOT_CALLS then
			Joker.call(m.play, i, rng:NextInteger(1, #m.players))
		end
	end
end

-- Waits for the pull of this turn. AI players and the people whose seat they take over are
-- looked at as it goes, so it doesn't matter when somebody leaves or sits down.
local function watchTurn(m: TableMatch.Match)
	local play: Joker.Match = m.play
	local turn = m.turn
	local to, from = m.players[play.turn], m.players[play.from]
	local pushAt = rng:NextNumber(BOT_PUSHES[1], BOT_PUSHES[2])
	local pushed = false
	local pullAt: number? = nil
	local reachAt = 0
	while host.isOn(m) and m.phase == "pull" and m.turn == turn do
		local waited = now() - m.at
		if from.bot and not pushed and waited >= pushAt then
			pushed = true
			local lift = Joker.botLift(play, from.nerve, rng)
			if lift ~= play.lift then
				play.lift = lift
				host.broadcast()
			end
		end
		if to.bot then
			if not pullAt then
				local range = if from.bot then BOT_PULLS else BOT_PULLS_FROM_PERSON
				pullAt = math.max(waited, 0) + rng:NextNumber(range[1], range[2])
				reachAt = waited + 1
			end
			if waited >= pullAt :: number then
				pull(m, Joker.botPull(play, to.nerve, rng))
				return
			elseif not from.bot and waited >= reachAt then
				-- Its hand goes over the cards while you try to talk it into one.
				reachAt = waited + rng:NextNumber(0.7, 1.3)
				if Joker.reach(play, play.turn, anySlot(play)) then
					host.broadcast()
				end
			end
		elseif waited >= Joker.THINK_TIME + LAG_ALLOWANCE or not TablePlayers.waitFor(to, waited) then
			to.missed += 1
			pull(m, play.hover or anySlot(play))
			return
		end
		task.wait(0.1)
	end
end

nextPull = function(m: TableMatch.Match)
	m.turn += 1
	m.flip = nil
	pulled = nil
	botCalls(m)
	host.enter(m, "pull")
	task.spawn(watchTurn, m)
end

local function startRound(m: TableMatch.Match)
	Joker.deal(m.play, rng)
	m.flip, m.show = nil, nil
	pulled = nil
	host.enter(m, "deal")
	host.after(m, if m.play.number == 1 then Joker.OPEN_TIME else Joker.DEAL_TIME, nextPull)
end

local function act(m: TableMatch.Match, index: number, turn: number, kind: string, value: number): boolean
	local play: Joker.Match = m.play
	if kind == "point" then
		return (m.phase == "pull" or m.phase == "show") and Joker.call(play, index, value)
	elseif m.phase ~= "pull" or m.turn ~= turn then
		return false
	elseif kind == "lift" then
		return Joker.lift(play, index, value)
	elseif kind == "mix" then
		return Joker.mix(play, index, rng)
	elseif kind == "reach" then
		return Joker.reach(play, index, value)
	elseif kind == "pull" and index == play.turn and play.players[play.from].hand[value] then
		m.players[index].missed = 0
		pull(m, value)
		return true
	end
	return false
end

host = TableMatch.new({
	name = "Joker",
	remote = "Joker",
	prize = Joker.PRIZE,
	new = Joker.new,
	first = startRound,
	winner = Joker.winner,
	act = act,
	private = function(m, index)
		local play: Joker.Match = m.play
		local own = play.players[index]
		local mine = pulled and (pulled.to == index or pulled.from == index)
		return {
			hand = own.hand,
			had = own.had,
			call = own.call,
			mayCall = Joker.mayCall(play, index),
			card = if mine and pulled then pulled.card else nil,
		}
	end,
	view = function(m, state)
		local play: Joker.Match = m.play
		for i, p in play.players do
			state.players[i].cards = #p.hand
		end
		state.rounds = play.rounds
		state.last = Joker.isLast(play)
		state.firstOut = Joker.outPays(play, 1)
		state.mountain = play.mountain
		state.full = play.full
		state.open = Joker.isOpen(play)
		state.mixes = play.mixes
		if m.phase == "pull" then
			state.to, state.from = play.turn, play.from
			state.lift, state.hover = play.lift, play.hover
		end
	end,
})

return host
