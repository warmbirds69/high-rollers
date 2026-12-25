--!strict
-- Runs the Final Card at the end of a match whose tiebreakers were ties too (rules:
-- Shared/Games/FinalCard). The same for every table game: TableMatch calls it, and it says
-- who won. Everyone sees who takes which card; the numbers are only sent once nobody can grab
-- any more. Whoever takes too long gets one from the dealer.
--
-- Remotes: Final_State (to everyone), Final_Grab (from players).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FinalCard = require(ReplicatedStorage.Shared.Games.FinalCard)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local TablePlayers = require(script.Parent.TablePlayers)

local FinalRound = {}

local LAG_ALLOWANCE = 0.4 -- a grab may arrive this late
local BOT_GRABS = { 1.2, 5 } -- seconds before an AI player takes a card
local BOT_GRABS_ALONE = { 0.6, 2 } -- the same when no person has one to take

-- What it needs of a TableMatch match and of the TableMatch that runs it.
type Match = {
	phase: string,
	at: number,
	players: { TablePlayers.Entry },
	turn: number,
	final: any,
}
export type Host = {
	isOn: (any) -> boolean,
	enter: (any, string) -> (),
	after: (any, number, (any) -> ()) -> (),
	broadcast: () -> (),
}

local rng: any = Random.new()
local current: { host: Host, m: Match }? = nil

local function now(): number
	return workspace:GetServerTimeNow()
end

-- The final's part of the state.
function FinalRound.view(m: Match): { [string]: any }
	local final = m.final
	return {
		who = final.who,
		owners = final.owners,
		cards = if final.order then final.cards else nil,
		order = final.order,
	}
end

local function reveal(host: Host, m: Match, done: (number) -> ())
	local final = m.final
	for _, i in final.who do
		if not FinalCard.cardOf(final, i) then
			m.players[i].missed += 1
			FinalCard.grab(final, i, FinalCard.anyCard(final, rng))
		end
	end
	local order, winner = FinalCard.settle(final, rng)
	final.order = order
	host.enter(m, "flip")
	local _, total = FinalCard.beats(#order)
	host.after(m, total, function()
		done(winner)
	end)
end

-- Waits until everyone has a card. Looks at the players as it goes, so it doesn't matter when
-- somebody leaves or sits down.
local function watch(host: Host, m: Match, done: (number) -> ())
	local final = m.final
	local person = false
	for _, i in final.who do
		person = person or not m.players[i].bot
	end
	local range = if person then BOT_GRABS else BOT_GRABS_ALONE
	local grabAt: { [number]: number } = {}
	while host.isOn(m) do
		local waited = now() - m.at
		local waiting, changed = false, false
		for _, i in final.who do
			local p = m.players[i]
			if FinalCard.cardOf(final, i) then
				continue
			elseif p.bot then
				grabAt[i] = grabAt[i] or math.max(waited, 0) + rng:NextNumber(range[1], range[2])
				if waited >= grabAt[i] then
					changed = FinalCard.grab(final, i, FinalCard.anyCard(final, rng)) or changed
				else
					waiting = true
				end
			elseif TablePlayers.waitFor(p, waited) then
				waiting = true
			end
		end
		if changed then
			host.broadcast()
		end
		if waited >= FinalCard.THINK_TIME + LAG_ALLOWANCE then
			break
		elseif not waiting then
			task.wait(0.6) -- the last card taken is seen before they turn
			break
		end
		task.wait(0.1)
	end
	if host.isOn(m) then
		reveal(host, m, done)
	end
end

-- `tied`: the players still in it. Calls `done` with the winner, unless the match ends first.
function FinalRound.play(host: Host, m: Match, tied: { number }, done: (number) -> ())
	m.final = FinalCard.new(tied, rng)
	m.turn += 1
	current = { host = host, m = m }
	host.enter(m, "deal")
	host.after(m, FinalCard.DEAL_TIME, function()
		host.enter(m, "grab")
		task.spawn(watch, host, m, done)
	end)
end

function FinalRound.init()
	NetServer.on("Final_Grab", function(player: Player, turn: number, card: number)
		local c = current
		if not (c and c.host.isOn(c.m) and c.m.phase == "grab" and c.m.turn == turn) then
			return
		end
		local i = TablePlayers.indexOf(c.m.players, player)
		if i and FinalCard.grab(c.m.final, i, card) then
			c.m.players[i].picks += 1
			c.m.players[i].missed = 0
			c.host.broadcast()
		end
	end)
end

return FinalRound
