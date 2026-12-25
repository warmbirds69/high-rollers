--!nonstrict
-- Dealer's Run on your screen: StayLeaveHud with this game's words. The line under the strip
-- says how many of the cards left would end the run.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local DealersRun = require(ReplicatedStorage.Shared.Games.DealersRun)
local StayLeaveHud = require(script.Parent.Parent.Components.StayLeaveHud)

local function an(card: number): string
	return if card == 8 or card == 11 then `an {card}` else `a {card}`
end

local function sayFlip(hud, s)
	local flip = s.flip
	if not hud.revealed then
		if DealersRun.tension(flip.risk) > 0.25 then
			hud.say("Here it comes…", Theme.Color.GoldSoft)
		else
			hud.say("The dealer turns a card")
		end
	elseif flip.hit then
		hud.sayCaught("The run is over and you were still in. No points")
	else
		hud.say(`{flip.card} × {flip.worth // flip.card} = {flip.worth} points on the pile`)
	end
end

local function saySafe(hud, s)
	if hud.revealed then
		hud.say(
			`The next card was {an(s.show.next)}{if s.show.repeats then ": a repeat!" else ". It was safe"}`,
			if s.show.repeats then Theme.Color.DangerSoft else Theme.Color.Text
		)
	else
		hud.say("Everyone got out. What was next?", Theme.Color.GoldSoft)
	end
end

return StayLeaveHud.new({
	name = "Run",
	think = DealersRun.THINK_TIME,
	title = "DEALER'S RUN",
	round = "Run",
	rounds = DealersRun.ROUNDS,
	last = "Every card counts double!",
	say = {
		shuffle = function(hud)
			hud.sayStandings()
		end,
		flip = sayFlip,
		safe = saySafe,
	},
	pop = {
		shuffle = function(hud)
			return hud.roundName()
		end,
		flip = function(_, s)
			if s.flip.hit then
				return `A SECOND {s.flip.card}!`, Theme.Color.DangerSoft
			end
			return `+{s.flip.worth}`
		end,
	},
	notes = function(s, live)
		local times = DealersRun.POINTS * (#s.out + 1) * (if s.last then 2 else 1)
		return `Next card pays × {times}`,
			if live > 1 then `{s.pile} alone, or split it` else `Take all {s.pile}`
	end,
	danger = function(s)
		if s.phase ~= "pick" then
			return nil
		end
		return `{s.bad} of the {s.cards} cards left {if s.bad == 1 then "ends" else "end"} the run`,
			s.bad / math.max(1, s.cards) > 0.25
	end,
	leftWith = function()
		return nil
	end,
})
