--!nonstrict
-- Meltdown on your screen: StayLeaveHud with this game's words. The line under the strip says
-- how much of the reactor has melted.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Meltdown = require(ReplicatedStorage.Shared.Games.Meltdown)
local StayLeaveHud = require(script.Parent.Parent.Components.StayLeaveHud)

local hud: any
hud = StayLeaveHud.new({
	name = "Melt",
	think = Meltdown.THINK_TIME,
	title = "MELTDOWN",
	round = "Round",
	rounds = Meltdown.ROUNDS,
	last = "Everything counts double!",
	say = {
		deal = function(self)
			self.sayStandings()
		end,
		spin = function(self, s)
			if not self.revealed then
				self.say(
					if s.flip.risk == 0 then "The first spin is always safe" else "Here it goes…",
					if s.flip.risk == 0 then nil else Theme.Color.GoldSoft
				)
			elseif s.flip.hit then
				self.sayCaught(`{s.flip.lost} points gone. You were still in`)
			else
				self.say("Safe! That slice melts")
			end
		end,
		clear = function(self)
			self.say("Everyone got out in time", Theme.Color.GoldSoft)
		end,
	},
	pop = {
		deal = function(self)
			return self.roundName()
		end,
		spin = function(_, s)
			if s.flip.hit then
				return "MELTDOWN!", Theme.Color.DangerSoft
			end
			return `+{s.flip.added}`
		end,
	},
	notes = function(s, live)
		return `Next safe spin adds {s.adds}`,
			if live > 1 then `Take {s.share}, melt a slice` else `Take all {s.share}`
	end,
	danger = function(s)
		if s.phase == "over" or (s.phase == "spin" and s.flip.hit and hud.revealed) then
			return nil
		end
		-- What this phase melts counts once it is seen.
		local hot = #s.hot
		if not hud.revealed then
			if s.phase == "show" then
				hot -= #s.show.melted
			elseif s.phase == "spin" and not s.flip.hit then
				hot -= 1
			end
		end
		return `{hot} of {s.slices} slices melted`, hot / s.slices > 0.3
	end,
	leftWith = function(_, s)
		local melted = #s.show.melted
		if melted == 0 then
			return nil
		end
		return if melted == 1 then " A slice melts" else ` {melted} slices melt`
	end,
})

return hud
