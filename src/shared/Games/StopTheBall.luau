--!strict
-- Stop the Ball: the rules, with no Roblox objects in them (unit-tested with Lune).
--
-- Everyone has a ball racing round the rim of one wheel. Each player gets one tap: their
-- ball drops into a lane and slides to a stop. The balls furthest from the gold target go
-- out, until the last two race for the House Prize. Balls in the same lane bump. Nothing
-- in a round is random once it starts, and nobody pays in or stakes anything.
--
-- A round moves in fixed ticks, so the server and every client work out exactly the same
-- result from the same start (Params) and the same brake ticks. A brake that arrives late
-- because of lag is applied at the tick it was pressed: the round is simply played again
-- from the start up to now (see `brake`).

local StopTheBall = {}

local TAU = math.pi * 2

StopTheBall.TICK = 1 / 120 -- seconds
StopTheBall.READY = 3.2 -- seconds the balls roll before anyone can brake
StopTheBall.SLAM_TIME = 3.4 -- seconds for the dealer to put the wheel on the table
StopTheBall.WINDOW = 8 -- seconds to brake in; after that balls brake by themselves
StopTheBall.MIN_BALLS = 3
StopTheBall.MAX_BALLS = 9
StopTheBall.CM = 49 -- an angle on the wheel, shown to players as centimetres
StopTheBall.PERFECT_CM = 1.5
StopTheBall.PRIZE = 100 -- House Prize in Table Chips, put up by the house

-- The wheel's own measurements (the model in Shared/Models/BallWheel is built to these).
StopTheBall.WHEEL = table.freeze({
	outer = 7.8,
	rim = 6.6, -- where balls race
	rimHeight = 0.99,
	laneHeight = 0.55,
	ball = 0.27, -- radius
	lanes = table.freeze({ 5, 4.35, 5.65 }),
	stand = 2.6, -- the flat middle where the House Prize sits
	standHeight = 0.65,
})

local SIZE = StopTheBall.WHEEL.ball * 2
local BOUNCE = 0.3
local PLOW = 2 -- moving balls push harder, so hitting a resting ball shifts it
local GRIP = 2 -- a ball that has been hit slows down faster
local HEAVY = 0.8 -- resting balls get harder to move...
local HEAVY_TIME = 3 -- ...over this many seconds
local DROP = 0.3 -- seconds to drop from the rim into a lane; no bumps until then
StopTheBall.HEAVY_TIME = HEAVY_TIME
StopTheBall.DROP = DROP

export type Twist = "warm" | "fast" | "back" | "dark" | "move"
StopTheBall.TWISTS = table.freeze({
	warm = table.freeze({ name = "Warm-up", tip = "Brake as you cross the white line" }),
	fast = table.freeze({ name = "Full speed", tip = "Everything is quicker" }),
	back = table.freeze({ name = "Reverse", tip = "The balls go the other way" }),
	dark = table.freeze({ name = "Lights out", tip = "The target goes dark. Remember where it was" }),
	move = table.freeze({ name = "Moving target", tip = "It keeps moving until the clock runs out" }),
})
StopTheBall.LATER_TWISTS = table.freeze({ "fast", "back", "dark", "move" } :: { Twist })
StopTheBall.DARK_AFTER = 1.6 -- seconds into a Lights out round

-- How many balls go out in a round that starts with n.
function StopTheBall.outs(n: number): number
	return if n >= 5 then 2 else 1
end

function StopTheBall.wrap(angle: number): number
	return (angle + math.pi) % TAU - math.pi
end
local wrap = StopTheBall.wrap

export type Start = { index: number, angle: number, lane: number }
export type Params = {
	number: number, -- round number, from 1
	twist: Twist,
	dir: number, -- 1 or -1
	speed: number, -- radians a second
	slide: number, -- radians a braked ball travels
	target: number, -- the target's angle when the round goes
	drift: number, -- how fast the target moves (radians a second)
	balls: { Start },
}

export type Ball = {
	index: number,
	lane: number,
	angle: number,
	speed: number, -- along the round's direction
	braked: boolean,
	late: boolean, -- braked by the clock
	age: number, -- seconds since it braked
	rest: number, -- seconds it has been still
	hits: number, -- times it was hit
	bumps: number, -- times it hit someone
	own: number, -- where it would have stopped with nobody in the way
}
export type Bump = { tick: number, by: number, hit: number, force: number }
export type Round = {
	params: Params,
	tick: number,
	balls: { Ball },
	brakes: { [number]: number }, -- player index -> tick
	bumps: { Bump },
	done: boolean,
	doneTick: number,
}

type Rng = { NextNumber: (any) -> number }

-- The start of a round for the players still in (`alive` holds their indexes).
function StopTheBall.newParams(alive: { number }, number: number, twist: Twist, rng: Rng): Params
	local n = #alive
	local laps = { 3, 2.75, 2.55, 2.35, 2.2 } -- seconds a lap takes
	local lap = laps[math.clamp(number, 1, #laps)] * (if twist == "fast" then 0.78 else 1)
	local dir = if twist == "back" then -1 else 1
	local off = rng:NextNumber() * TAU
	local balls: { Start } = {}
	for k, index in alive do
		-- Three lanes with a full table, one for the last three, so rivals always meet.
		local lane = if n <= 3 then 1 elseif n <= 5 then 2 + (k + number) % 2 else 1 + (k + number) % 3
		balls[k] = { index = index, angle = off + ((k + number * 2) % n) * TAU / n, lane = lane }
	end
	return {
		number = number,
		twist = twist,
		dir = dir,
		speed = TAU / lap,
		slide = 1.75 + (if twist == "fast" then 0.2 else 0),
		target = rng:NextNumber() * TAU,
		drift = if twist == "move" then 0.16 * dir else 0,
		balls = balls,
	}
end

-- The target's angle `t` seconds after the round goes.
function StopTheBall.targetAt(params: Params, t: number): number
	return params.target + params.drift * math.clamp(t, 0, StopTheBall.WINDOW)
end

local function reset(round: Round)
	round.tick = 0
	round.balls = {}
	round.bumps = {}
	round.done = false
	round.doneTick = 0
	for k, start in round.params.balls do
		round.balls[k] = {
			index = start.index,
			lane = start.lane,
			angle = start.angle,
			speed = round.params.speed,
			braked = false,
			late = false,
			age = 0,
			rest = 0,
			hits = 0,
			bumps = 0,
			own = 0,
		}
	end
end

function StopTheBall.newRound(params: Params): Round
	local round: Round = {
		params = params,
		tick = 0,
		balls = {},
		brakes = {},
		bumps = {},
		done = false,
		doneTick = 0,
	}
	reset(round)
	return round
end

local function mass(ball: Ball): number
	if ball.speed ~= 0 then
		return 1 + PLOW * math.min(1, math.abs(ball.speed))
	end
	return 1 + HEAVY * math.min(1, ball.rest / HEAVY_TIME)
end

local WINDOW_TICKS = math.floor(StopTheBall.WINDOW / StopTheBall.TICK + 0.5)
StopTheBall.WINDOW_TICKS = WINDOW_TICKS

local function step(round: Round)
	local h = StopTheBall.TICK
	local params = round.params
	local dir = params.dir
	local slowing = params.speed * params.speed / (2 * params.slide)
	local tick = round.tick
	local balls = round.balls
	for _, ball in balls do
		if not ball.braked then
			local at = round.brakes[ball.index]
			local late = tick >= WINDOW_TICKS
			if late or (at and tick >= at) then
				ball.braked = true
				ball.late = late
				ball.own = wrap(
					ball.angle + dir * params.slide - StopTheBall.targetAt(params, StopTheBall.WINDOW)
				) * dir
			end
		end
		if ball.braked then
			ball.age += h
			local sign = math.sign(ball.speed)
			local grip = if ball.hits > 0 or ball.speed < 0 then GRIP else 1
			ball.speed -= sign * slowing * grip * h
			if ball.speed * sign <= 0 then
				ball.speed = 0
			end
			ball.rest = if ball.speed == 0 then ball.rest + h else 0
		end
		ball.angle += ball.speed * dir * h
	end
	for i = 1, #balls do
		local a = balls[i]
		if a.braked and a.age > DROP then
			for j = i + 1, #balls do
				local b = balls[j]
				if b.lane == a.lane and b.braked and b.age > DROP then
					local gap = wrap(b.angle - a.angle) * dir
					local over = SIZE / StopTheBall.WHEEL.lanes[a.lane] - math.abs(gap)
					if over > 0 then
						local side = if gap < 0 then -1 else 1
						local ma, mb = mass(a), mass(b)
						local total = ma + mb
						a.angle -= side * over * mb / total * dir
						b.angle += side * over * ma / total * dir
						local closing = (a.speed - b.speed) * side
						if closing > 0 then
							local push = (1 + BOUNCE) * closing / total
							a.speed -= side * push * mb
							b.speed += side * push * ma
							if closing > 0.12 then
								-- The one behind did the hitting.
								local by = if side > 0 then a else b
								local hit = if side > 0 then b else a
								by.bumps += 1
								hit.hits += 1
								table.insert(
									round.bumps,
									{ tick = tick, by = by.index, hit = hit.index, force = closing }
								)
							end
						end
					end
				end
			end
		end
	end
	round.tick = tick + 1
	if params.drift ~= 0 and round.tick < WINDOW_TICKS then
		return
	end
	for _, ball in balls do
		if not ball.braked or ball.speed ~= 0 or ball.age <= DROP then
			return
		end
	end
	round.done = true
	round.doneTick = round.tick
end

-- Plays the round on to `tick` (stops by itself once every ball has settled).
function StopTheBall.advance(round: Round, tick: number)
	while round.tick < tick and not round.done do
		step(round)
	end
end

local function replay(round: Round)
	local now = round.tick
	reset(round)
	StopTheBall.advance(round, now)
end

-- Records a brake. If the round is already past that tick it is played again with the
-- brake in place. Returns false if that ball can't brake (twice, or after the clock).
function StopTheBall.brake(round: Round, index: number, tick: number): boolean
	if round.brakes[index] or tick < 0 or tick >= WINDOW_TICKS then
		return false
	end
	local known = false
	for _, start in round.params.balls do
		if start.index == index then
			known = true
		end
	end
	if not known then
		return false
	end
	round.brakes[index] = tick
	if tick < round.tick then
		replay(round)
	end
	return true
end

-- Clients: the server counted this brake at `tick`, whatever was guessed before.
function StopTheBall.correct(round: Round, index: number, tick: number)
	if round.brakes[index] ~= tick then
		round.brakes[index] = tick
		replay(round)
	end
end

function StopTheBall.ballOf(round: Round, index: number): Ball?
	for _, ball in round.balls do
		if ball.index == index then
			return ball
		end
	end
	return nil
end

-- How far past (+) or short of (-) the target a ball is right now, as an angle.
function StopTheBall.offset(round: Round, ball: Ball): number
	return wrap(ball.angle - StopTheBall.targetAt(round.params, round.tick * StopTheBall.TICK))
		* round.params.dir
end

function StopTheBall.cm(offset: number): number
	return math.abs(offset) * StopTheBall.CM
end

export type Place = { index: number, off: number, own: number, hits: number, bumps: number }

-- The finished round, closest first, and who goes out.
function StopTheBall.result(round: Round): ({ Place }, { number })
	local rank: { Place } = {}
	for k, ball in round.balls do
		rank[k] = {
			index = ball.index,
			off = StopTheBall.offset(round, ball),
			own = ball.own,
			hits = ball.hits,
			bumps = ball.bumps,
		}
	end
	table.sort(rank, function(a, b)
		local da, db = math.abs(a.off), math.abs(b.off)
		return if da == db then a.index < b.index else da < db
	end)
	local lost = {}
	for k = #rank - StopTheBall.outs(#rank) + 1, #rank do
		table.insert(lost, rank[k].index)
	end
	return rank, lost
end

-- When an AI player brakes: it picks one of the times its ball passes the braking point
-- and misses by a human amount. `skill` is its usual error in seconds (0.05 sharp,
-- 0.15 relaxed). `from`: earliest tick, for one that takes over in the middle of a round.
function StopTheBall.botTick(params: Params, index: number, skill: number, rng: Rng, from: number?): number
	local start: Start? = nil
	for _, s in params.balls do
		if s.index == index then
			start = s
		end
	end
	assert(start, "that ball isn't in this round")
	local goal = StopTheBall.targetAt(params, StopTheBall.WINDOW) - params.dir * params.slide
	local t = ((goal - start.angle) * params.dir) % TAU / params.speed
	local earliest = math.max(0.25, (from or 0) * StopTheBall.TICK + 0.2)
	local times = {}
	while t < StopTheBall.WINDOW do
		if t > earliest then
			table.insert(times, t)
		end
		t += TAU / params.speed
	end
	local pick = times[math.floor(rng:NextNumber() * #times) + 1] or earliest
	local wobble = math.sqrt(-2 * math.log(1 - rng:NextNumber())) * math.cos(TAU * rng:NextNumber())
	local harder = if params.twist == "dark" then 1.4 elseif params.twist == "move" then 1.5 else 1
	local tick = math.floor((pick + wobble * skill * harder) / StopTheBall.TICK + 0.5)
	return math.clamp(tick, math.ceil((from or 0)), WINDOW_TICKS - 1)
end

return table.freeze(StopTheBall)
