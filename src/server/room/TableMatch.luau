--!strict
-- Runs a match of a table game. The game brings its rules and its phases; this keeps the
-- clock, sends the state to everyone and ends the match.
--
-- In most of them everyone picks in secret and all the picks are shown at once (Dealer's Run,
-- Hands Off, Meltdown): `spec.secret`. A game with turns (Don't Get the Joker) brings its own
-- moves instead (`spec.act`), and can add what only one player may see (`spec.private`).
--
-- A pick is never sent to anyone until the game shows it; until then players only see who has
-- picked. Every pick has a number (`turn`), so one that arrives late counts for nothing.
--
-- Tied players get a few extra rounds. After that the Final Card decides it (FinalRound), so a
-- match always ends. It has its own screens, for which the game's own make way.
--
-- After a match the table votes on playing again, for a bigger House Prize (TableStreak). A
-- Golden Game opens with its own show before the first round.
--
-- Who plays, bots, leaving and paying the House Prize: TablePlayers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FinalCard = require(ReplicatedStorage.Shared.Games.FinalCard)
local Streak = require(ReplicatedStorage.Shared.Games.Streak)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local FinalRound = require(script.Parent.FinalRound)
local MapSwitch = require(script.Parent.MapSwitch)
local TableGame = require(script.Parent.TableGame)
local TablePlayers = require(script.Parent.TablePlayers)
local TableStreak = require(script.Parent.TableStreak)

local TableMatch = {}

local BOT_THINKS = { 1.6, 6 } -- seconds an AI player takes to pick
local BOT_THINKS_ALONE = { 0.6, 2 } -- the same when no person has a pick to make
local START_LEAD = 0.2 -- a phase starts this long after it is sent, so nobody misses its start
local LAG_ALLOWANCE = 0.4 -- a pick may arrive this late
local OVER_TIME = 8 -- when there is no vote on playing again
local OPENING = "" -- the phase before the first round: nothing is sent yet

export type Match = {
	phase: string,
	at: number, -- server time this phase began
	players: { TablePlayers.Entry },
	turn: number, -- counts every pick of the match
	play: any, -- the match as the game's rules keep it; play.players[i] has score, live and pick
	flip: { [string]: any }?, -- what this phase brings, for the game's screens
	show: { [string]: any }?,
	winner: number?,
	tiebreaks: number, -- how many were started
	final: any, -- the Final Card, once it has come to that
	solo: boolean,
	bots: number, -- AI players asked for
	prize: number, -- House Prize in Table Chips
	streak: number, -- which match in a row this is
	left: TablePlayers.Left,
}
export type Spec = {
	name: string, -- its id in Config/Games
	remote: string, -- its remotes are <remote>_State and _Pick or _Act
	new: (count: number) -> any, -- the rules' match
	first: (Match) -> (), -- starts the first round, and every one after it
	winner: (play: any) -> number?, -- after a round; nil = play another, a tiebreak if play.tied
	view: (Match, state: { [string]: any }) -> (), -- adds the game's own part of the state
	secret: Secret?,
	-- A player's move, sent as <remote>_Act; returns whether it counts.
	act: ((Match, index: number, turn: number, kind: string, value: number) -> boolean)?,
	private: ((Match, index: number) -> any)?, -- sent to that player alone, as state.mine
}
export type Secret = { -- picks come in as <remote>_Pick
	think: number, -- seconds to pick
	locked: number, -- between the last pick and the reveal
	choose: (play: any, index: number, pick: any) -> boolean,
	bot: (play: any, index: number, nerve: number, rng: any) -> any, -- an AI player's pick
}
export type Result = { ok: boolean, message: string? }

local function now(): number
	return workspace:GetServerTimeNow()
end

function TableMatch.new(spec: Spec)
	local match: Match? = nil
	local rng = Random.new()
	local self = {}

	local function stateRemote(m: Match?): string
		return if m and m.final then "Final_State" else `{spec.remote}_State`
	end

	local function view(m: Match): { [string]: any }
		local players = {}
		for i, p in m.players do
			local own = m.play.players[i]
			players[i] = {
				id = p.id,
				name = p.name,
				bot = p.bot,
				seat = p.seat,
				score = own.score,
				live = own.live,
				got = own.got,
				caught = own.caught,
				locked = own.pick ~= nil,
			}
		end
		local state = {
			active = true,
			phase = m.phase,
			at = m.at,
			turn = m.turn,
			number = m.play.number,
			tied = m.play.tied,
			tiebreak = m.tiebreaks,
			players = players,
			flip = m.flip,
			show = m.show,
			winner = m.winner,
			prize = m.prize,
			streak = m.streak,
		}
		if m.final then
			state.final = FinalRound.view(m)
		else
			spec.view(m, state)
		end
		return state
	end

	-- The state as this person may see it.
	local function viewFor(m: Match, player: Player, state: { [string]: any }): { [string]: any }
		local index = if spec.private and not m.final then TablePlayers.indexOf(m.players, player) else nil
		if not index then
			return state
		end
		local own = table.clone(state)
		own.mine = (spec.private :: any)(m, index)
		return own
	end

	local function broadcast()
		local m = match
		if m and m.phase == OPENING then
			return
		end
		if not (m and spec.private and not m.final) then
			NetServer.fireAll(stateRemote(m), if m then view(m) else { active = false })
			return
		end
		local state = view(m)
		for _, player in Players:GetPlayers() do
			NetServer.fire(`{spec.remote}_State`, player, viewFor(m, player, state))
		end
	end

	-- Sends the state again when something changed within a phase.
	self.broadcast = broadcast

	-- Whether this match is still being played.
	function self.isOn(m: Match): boolean
		return match == m
	end

	-- Clears the table, which stays taken.
	local function close()
		local remote = stateRemote(match)
		match = nil
		NetServer.fireAll(remote, { active = false })
	end

	local function stop()
		close()
		TablePlayers.showBots({})
		TableGame.release(spec.name)
	end

	-- The match ends without a winner, and with it the streak.
	local function breakOff()
		TableStreak.stop()
		stop()
	end

	-- Starts a phase and sends it, with what it brings.
	function self.enter(m: Match, phase: string)
		m.phase = phase
		m.at = now() + START_LEAD
		broadcast()
	end

	-- Runs `nextStep` once this phase has lasted `seconds`, unless the match has ended.
	function self.after(m: Match, seconds: number, nextStep: (Match) -> ())
		task.delay(m.at + seconds - now(), function()
			if match == m then
				nextStep(m)
			end
		end)
	end

	-- Plays a match with these players. Its House Prize depends on the streak.
	local function open(list: { TablePlayers.Entry }, humans: number, bots: number)
		local prize, usual, streak = TableStreak.begin(spec.name)
		local m: Match = {
			phase = OPENING,
			at = now(),
			players = list,
			turn = 0,
			play = spec.new(#list),
			tiebreaks = 0,
			final = nil,
			solo = humans == 1,
			bots = bots,
			prize = prize,
			streak = streak,
			left = {},
		}
		match = m
		Log.info(
			spec.remote,
			`match {streak} in a row: {#list} players, {humans} people, House Prize {prize}`
		)
		TablePlayers.showBots(list)
		if prize > usual then
			m.at = now() + START_LEAD
			NetServer.fireAll("Streak_Golden", { at = m.at, prize = prize, usual = usual })
			self.after(m, Streak.GOLDEN_TIME, spec.first)
		else
			spec.first(m)
		end
	end

	-- After a match: the same game again if the table votes for it.
	local function askAgain(m: Match)
		-- With a map waiting there is no vote. The streak goes on if this game is picked again.
		if MapSwitch.isWaiting() then
			self.after(m, OVER_TIME, stop)
			return
		end
		local again, out = TableStreak.ask(function()
			return match == m
		end)
		if again == nil then
			return
		elseif not again then
			breakOff()
			return
		elseif MapSwitch.isWaiting() then
			stop()
			return
		end
		local list, humans, problem = TablePlayers.lineUp(spec.name, m.bots, out)
		if list then
			close()
			open(list, humans, m.bots)
		else
			breakOff()
			NetServer.fireAll("Economy_Notice", problem)
		end
	end

	local function finish(m: Match, winner: number)
		m.winner = winner
		self.enter(m, "over")
		TablePlayers.reward(m.players, spec.name, winner, m.prize, m.solo)
		TableStreak.won()
		Log.info(spec.remote, `match over, winner {m.players[winner].name}`)
		self.after(m, Streak.VOTE_FROM, askAgain)
	end

	-- A round is over: the next one, a tiebreak, the Final Card or the end of the match.
	function self.endRound(m: Match)
		local winner = spec.winner(m.play)
		local tied = m.play.tied
		if winner then
			finish(m, winner)
		elseif not TablePlayers.anyHuman(m.players) then
			breakOff()
		elseif tied and FinalCard.isDue(m.tiebreaks) then
			Log.info(spec.remote, `{#tied} still tied: Final Card`)
			NetServer.fireAll(`{spec.remote}_State`, { active = false })
			FinalRound.play(self :: any, m, tied, function(best)
				finish(m, best)
			end)
		else
			m.tiebreaks += if tied then 1 else 0
			spec.first(m)
		end
	end

	-- Everyone has picked, or the people who haven't are away.
	local function allIn(m: Match, waited: number): boolean
		for i, p in m.players do
			local own = m.play.players[i]
			if own.live and own.pick == nil and TablePlayers.waitFor(p, waited) then
				return false
			end
		end
		return true
	end

	local function planBot(m: Match, index: number)
		local range = BOT_THINKS_ALONE
		for i, p in m.players do
			if not p.bot and m.play.players[i].live then
				range = BOT_THINKS
			end
		end
		local turn = m.turn
		local entry = m.players[index]
		task.delay(rng:NextNumber(range[1], range[2]), function()
			if match ~= m or m.phase ~= "pick" or m.turn ~= turn or not entry.bot then
				return
			end
			local secret = spec.secret :: Secret
			if secret.choose(m.play, index, secret.bot(m.play, index, entry.nerve, rng)) then
				broadcast()
			end
		end)
	end

	-- Everyone still in picks; then `show`. Whoever didn't pick in time has no pick there.
	function self.pick(m: Match, show: (Match) -> ())
		local secret = spec.secret :: Secret
		m.turn += 1
		m.flip, m.show = nil, nil
		self.enter(m, "pick")
		for i, p in m.players do
			if p.bot and m.play.players[i].live then
				planBot(m, i)
			end
		end
		local turn = m.turn
		task.spawn(function()
			while match == m and m.turn == turn do
				local waited = now() - m.at
				if waited >= secret.think + LAG_ALLOWANCE then
					break
				elseif allIn(m, waited) then
					task.wait(secret.locked)
					break
				end
				task.wait(0.1)
			end
			if match == m and m.turn == turn then
				for i, p in m.players do
					local own = m.play.players[i]
					if own.live then
						p.missed = if own.pick == nil then p.missed + 1 else 0
					end
				end
				show(m)
			end
		end)
	end

	-- Starts a match with everyone at the table and up to `bots` AI players.
	function self.begin(player: Player, bots: number): Result
		local list, humans, problem = TablePlayers.lineUp(spec.name, bots)
		if not list then
			return { ok = false, message = problem }
		end
		if not TableGame.claim(spec.name) then
			return { ok = false, message = "A game is already running at the table." }
		end
		Log.info(spec.remote, `{player.Name} started a match`)
		open(list, humans, bots)
		return { ok = true }
	end

	local function onPick(player: Player, turn: number, pick: any)
		local m = match
		if not m or m.phase ~= "pick" or m.turn ~= turn then
			return
		end
		local i = TablePlayers.indexOf(m.players, player)
		if i and (spec.secret :: Secret).choose(m.play, i, pick) then
			m.players[i].picks += 1
			broadcast()
		end
	end

	local function onAct(player: Player, turn: number, kind: string, value: number)
		local m = match
		local i = if m then TablePlayers.indexOf(m.players, player) else nil
		if m and i and (spec.act :: any)(m, i, turn, kind, value) then
			m.players[i].picks += 1
			if match == m then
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
			if m.phase == "pick" and m.play.players[i].live then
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
			Log.info(spec.remote, "only AI players left: match stopped")
			breakOff()
		end
	end

	-- Leave game: an AI player plays on for this person and they stay in their seat. With only
	-- AI players left the match ends.
	function self.leave(player: Player): Result
		local m = match
		if not (m and TablePlayers.indexOf(m.players, player)) then
			return { ok = false, message = "You're not playing in this game." }
		end
		if m.phase == "over" then
			return { ok = false, message = "The game is already finishing." }
		end
		m.left[player.UserId] = true
		Log.info(spec.remote, `{player.Name} left the game`)
		onSeats()
		if match == m then
			TableGame.announceLeave(player)
		end
		return { ok = true }
	end

	function self.init()
		if spec.secret then
			NetServer.on(`{spec.remote}_Pick`, onPick)
		end
		if spec.act then
			NetServer.on(`{spec.remote}_Act`, onAct)
		end
	end

	function self.start()
		TablePlayers.watch(onSeats, function(player)
			local m = match
			if m and m.phase ~= OPENING then
				NetServer.fire(stateRemote(m), player, viewFor(m, player, view(m)))
			end
		end)
	end

	return self
end

return TableMatch
