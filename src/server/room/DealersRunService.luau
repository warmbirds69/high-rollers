--!strict
-- Runs Dealer's Run at the room's table (rules: Shared/Games/DealersRun; the clock, the picks
-- and the players: TableMatch). The dealer shuffles, turns two cards, and from then on
-- everyone still in picks Stay or Leave before each card.
--
-- The server holds the deck. A card is sent the moment the dealer turns it, when nobody can
-- pick any more.
--
-- Remotes: Run_State (to everyone), Run_Pick (from players).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DealersRun = require(ReplicatedStorage.Shared.Games.DealersRun)
local TableMatch = require(script.Parent.TableMatch)

local rng: any = Random.new()
local host: any = nil
local nextCard: (TableMatch.Match) -> ()

local function showPicks(m: TableMatch.Match)
	local run: DealersRun.Run = m.play
	local picks = {}
	for _, i in DealersRun.live(run) do
		table.insert(picks, { index = i, leave = run.players[i].pick == true })
	end
	local before = run.pile
	local split = DealersRun.settle(run)
	m.show = { picks = picks, left = split.left, each = split.each, before = before }
	host.enter(m, "show")
	host.after(m, DealersRun.SHOW_TIME, function()
		if #DealersRun.live(run) > 0 then
			nextCard(m)
			return
		end
		-- Nobody is left in the run: show what they got away from.
		local card = run.deck[#run.deck]
		m.show = { next = card, repeats = table.find(run.out, card) ~= nil }
		host.enter(m, "safe")
		host.after(m, DealersRun.SAFE_TIME, host.endRound)
	end)
end

nextCard = function(m: TableMatch.Match)
	local run: DealersRun.Run = m.play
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
	host.enter(m, "flip")
	local _, turned = DealersRun.turnTimes(risk)
	if flip.hit then
		host.after(m, turned + DealersRun.CAUGHT_TIME, host.endRound)
	elseif #run.out < 2 then
		host.after(m, turned + DealersRun.READ_TIME, nextCard)
	else
		host.after(m, turned + DealersRun.READ_TIME, function()
			host.pick(m, showPicks)
		end)
	end
end

local function startRun(m: TableMatch.Match)
	DealersRun.deal(m.play, rng)
	m.show, m.flip = nil, nil
	host.enter(m, "shuffle")
	host.after(m, DealersRun.SHUFFLE_TIME, nextCard)
end

host = TableMatch.new({
	name = "DealersRun",
	remote = "Run",
	prize = DealersRun.PRIZE,
	secret = {
		think = DealersRun.THINK_TIME,
		locked = DealersRun.LOCKED_TIME,
		choose = DealersRun.choose,
		bot = function(run, index, nerve, random)
			return random:NextNumber() < DealersRun.leaveChance(run, index, nerve)
		end,
	},
	new = DealersRun.new,
	first = startRun,
	winner = DealersRun.winner,
	view = function(m, state)
		local run: DealersRun.Run = m.play
		state.last = DealersRun.isLast(run)
		state.out = run.out
		state.pile = run.pile
		state.bad = DealersRun.bad(run)
		state.cards = #run.deck
	end,
})

return host
