--!strict
-- Stop the Ball on this player's screen: plays each round from what the server sends
-- (Ball_State, Ball_Brake), moves the wheel, the balls, the dealer and the camera, and
-- sends this player's press. Your own press shows at once; if the server counted it at a
-- slightly different moment, or someone's brake arrives late, the round is played again
-- and the balls glide to where they should be.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local StopTheBall = require(ReplicatedStorage.Shared.Games.StopTheBall)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local BallHud = require(script.Parent.Parent.UI.Screens.BallHud)
local BallWheel = require(script.Parent.BallWheel)
local ChipStacks = require(script.Parent.ChipStacks)
local Dealer = require(script.Parent.DealerController)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableSpot = require(script.Parent.TableSpot)

local StopTheBallTable = {}

local W = StopTheBall.WHEEL
local TICK = StopTheBall.TICK
local PRIZE_CHIPS = 9
local FOV = 46
local PITCH = math.rad(68) -- how steeply the camera looks down on the wheel

local map: Instance
local folder: Folder
local rig: BallWheel.Rig? = nil
local state: any = nil
local round: StopTheBall.Round? = nil
local glide: { [number]: number } = {} -- how far each ball is still drawn from where it is
local flying: { [number]: boolean } = {} -- knocked-out balls on their way off the wheel
local lastBump = 0
local lastCount = 99
local landed = false
local roundAt = 0 -- server time braking opened in this round
local ceiling = 60 -- the highest the camera may go, set by lookUp
local sweep = 0 -- eases the camera in on the target at the end of a round

local function now(): number
	return workspace:GetServerTimeNow()
end

local function marker(name: string): BasePart?
	local markers = map:FindFirstChild("Markers")
	local found = markers and markers:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
end

local function myIndex(): number?
	if state and state.players then
		for i, p in state.players do
			if p.id == Players.LocalPlayer.UserId then
				return i
			end
		end
	end
	return nil
end

---------------------------------------------------------------- camera

-- Looks down on the wheel from the room camera's side, as close as the screen allows, with
-- the whole wheel between the strip at the top and the button at the bottom.
-- Never above the ceiling: where that is too close for the whole wheel, the lens gets wider.
local function wheelView(focus: Vector3, zoom: number): (CFrame, number)
	local r = rig :: BallWheel.Rig
	local camera = workspace.CurrentCamera
	local home = r.home.Position
	local from = marker("RoomCamera")
	local side = if from then (from.Position - home) * Vector3.new(1, 0, 1) else Vector3.new(0, 0, -1)
	side = if side.Magnitude > 0.1 then side.Unit else Vector3.new(0, 0, -1)
	local size = camera.ViewportSize
	local radius = W.outer * r.scale * 1.04 -- a little room round the raised rim
	local top, bottom = BallHud.clearArea(size.Y)
	local across, down = math.cos(PITCH) * radius, math.sin(PITCH) * radius
	-- How far the wheel reaches above and below the middle of the view from `distance`: the
	-- near half looks bigger. Returns that and half the height of the lens needed to fit it.
	local function reach(distance: number): (number, number, number)
		local far, near = down / (distance + across), down / (distance - across)
		local wide = radius * 1.05 / distance / (size.X / math.max(size.Y, 1))
		return far, near, math.max((far + near) / 2 / (bottom - top), wide)
	end
	local normal = math.tan(math.rad(FOV / 2))
	local distance = radius * 3
	for _ = 1, 8 do
		local _, _, half = reach(distance)
		distance *= half / normal
	end
	distance = math.min(distance, (ceiling - home.Y) / math.sin(PITCH))
	local far, near, half = reach(distance)
	local offset = side * math.cos(PITCH) + Vector3.new(0, math.sin(PITCH), 0)
	-- Tip the camera so the wheel sits in the middle of the clear area, not of the screen.
	local tip = math.atan((far - near) / 2) + math.atan(half * (top + bottom - 1))
	return CFrame.lookAt(focus + offset * distance * zoom, focus) * CFrame.Angles(tip, 0, 0),
		math.deg(math.atan(half)) * 2
end

-- What hangs over the table. The camera stays under the ceiling; lamps would come between it
-- and the wheel, so they are hidden (on this screen only) while the camera is up there.
local lamps: { BasePart } = {}

local function lookUp(r: BallWheel.Rig)
	local home = r.home.Position
	local reach = W.outer * r.scale
	ceiling = home.Y + 60
	lamps = {}
	for _, part in map:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local at, size = part.CFrame, part.Size / 2
			local function half(axis: Vector3): number
				return math.abs(at.RightVector:Dot(axis)) * size.X
					+ math.abs(at.UpVector:Dot(axis)) * size.Y
					+ math.abs(at.LookVector:Dot(axis)) * size.Z
			end
			local low = at.Y - half(Vector3.yAxis)
			local x, z = half(Vector3.xAxis), half(Vector3.zAxis)
			if
				low > home.Y + 5
				and math.abs(at.X - home.X) < x + reach
				and math.abs(at.Z - home.Z) < z + reach
			then
				if math.max(x, z) < reach * 1.5 then
					table.insert(lamps, part)
				else
					ceiling = math.min(ceiling, low - 0.3)
				end
			end
		end
	end
end

local function showLamps(shown: boolean)
	for _, part in lamps do
		part.LocalTransparencyModifier = if shown then 0 else 1
	end
end

-- A shot whose lens can change as it goes.
local function setWheelShot(ease: number, get: () -> (CFrame, number))
	local shot: RoomCamera.Shot
	shot = {
		get = function()
			if not rig then
				return workspace.CurrentCamera.CFrame
			end
			local at, fov = get()
			shot.fov = fov
			return at
		end,
		fov = FOV,
		ease = ease,
	}
	RoomCamera.setShot(shot)
end

local function followWheel()
	showLamps(false)
	setWheelShot(4.5, function()
		local r = rig :: BallWheel.Rig
		local focus = r.home.Position
		if round and sweep > 0 then
			local target = r:point(StopTheBall.targetAt(round.params, math.huge), W.lanes[1], 0.5)
			focus = focus:Lerp(target, sweep)
		end
		return wheelView(focus, 1 - 0.42 * sweep)
	end)
end

---------------------------------------------------------------- the dealer's slam

local function makeRig(): BallWheel.Rig?
	if rig then
		return rig
	end
	local spot = TableSpot.find(map)
	if not spot then
		return nil
	end
	local r = BallWheel.new(folder, spot)
	r:setLights(false, 0, 1)
	rig = r
	lookUp(r)
	return r
end

local function impact(r: BallWheel.Rig)
	landed = true
	r:pose(r.home, 1)
	r:setPrize(PRIZE_CHIPS)
	RoomCamera.kick(0.9, 0.55)
	ChipStacks.jolt()
	TableFx.sound("collide.wav", 0.8, 0.55)
	TableFx.sound("bass.wav", 0.5, 0.8)
	-- Every chip on the table jumps and rattles back down.
	Sfx.play("chipClack", { at = r.home.Position })
	Sfx.play("chipClatter", { at = r.home.Position })
	task.delay(0.22, Sfx.play, "chipClatter", { at = r.home.Position, volume = 0.6, speed = 1.12 })
	task.delay(0.55, ChipStacks.setAway, true) -- nothing may stand in front of the wheel
	local at = r.home.Position
	TableFx.shockwave(folder, at + Vector3.new(0, 0.05, 0), W.outer * r.scale * 4.2)
	task.delay(0.09, TableFx.shockwave, folder, at + Vector3.new(0, 0.08, 0), W.outer * r.scale * 3)
	-- Dust and sparks thrown out all round the foot of the wheel.
	local puff = Instance.new("Part")
	puff.Anchored, puff.CanCollide, puff.CanQuery, puff.CanTouch = true, false, false, false
	puff.Transparency = 1
	puff.Shape = Enum.PartType.Cylinder
	puff.Size = Vector3.new(0.1, W.outer * r.scale * 2, W.outer * r.scale * 2)
	puff.CFrame = CFrame.new(at + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.rad(90))
	puff.Parent = folder
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
	dust.Shape = Enum.ParticleEmitterShape.Cylinder
	dust.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	dust.Rate = 0
	dust.Lifetime = NumberRange.new(0.5, 1.1)
	dust.Speed = NumberRange.new(5, 9)
	dust.Drag = 5
	dust.SpreadAngle = Vector2.new(25, 25)
	dust.Size = NumberSequence.new(0.6, 2.2)
	dust.Transparency = NumberSequence.new(0.65, 1)
	dust.Color = ColorSequence.new(Color3.fromRGB(196, 170, 214))
	dust.Parent = puff
	dust:Emit(46)
	TableFx.sparkle(puff, 50, Theme.Color.GoldSoft)
	local flash = Instance.new("PointLight")
	flash.Color = Theme.Color.GoldSoft
	flash.Range = 26
	flash.Brightness = 6
	flash.Parent = puff
	TweenService:Create(flash, TweenInfo.new(0.5), { Brightness = 0 }):Play()
	task.delay(1.5, function()
		puff:Destroy()
	end)
end

-- Everyone runs the slam from the same server time. He pulls the wheel up from behind
-- the table, small enough to carry, and it grows to full size as it comes down.
local function slamFrame(r: BallWheel.Rig, t: number)
	local keys = Dealer.SLAM_KEYS
	local root = Dealer.root()
	if t >= keys.impact or not root then
		if not landed and t >= 0 then
			impact(r)
			task.delay(0.75, function()
				if rig == r then
					followWheel()
				end
			end)
		end
		return
	end
	local left, right = Dealer.hand("Left"), Dealer.hand("Right")
	local look = root.CFrame.LookVector
	local hands = if left and right
		then (left.Position + right.Position) / 2
		else root.Position + Vector3.new(0, 3, 0)
	-- Its face towards the room while he holds it up.
	local facing = CFrame.lookAt(Vector3.zero, look) * CFrame.Angles(math.rad(-62), 0, 0)
	if t < keys.grab then
		r:pose(CFrame.new(hands - Vector3.new(0, 1.2, 0)) * facing, 0.05)
	elseif t < keys.throw then
		local grow = math.clamp((t - keys.grab) / (keys.up - keys.grab), 0, 1)
		local strain = math.clamp((t - keys.up) / (keys.throw - keys.up), 0, 1)
		local shake = strain * 0.05
		local size = 0.08 + 0.3 * grow + 0.06 * strain
		r:pose(
			CFrame.new(
				hands
					+ look * 0.3
					+ Vector3.new((math.random() - 0.5) * shake, 0.35 + size, (math.random() - 0.5) * shake)
			) * facing,
			size
		)
	else
		local f = (t - keys.throw) / (keys.impact - keys.throw)
		local start = root.Position + look * 0.8 + Vector3.new(0, 4.2, 0)
		local at = start:Lerp(r.home.Position, f * f) + Vector3.new(0, math.sin(f * math.pi) * 0.9, 0)
		r:pose(CFrame.new(at) * facing.Rotation:Lerp(r.home.Rotation, f), 0.44 + 0.56 * f)
	end
end

local function startSlam(at: number)
	local r = makeRig()
	if not r then
		return
	end
	landed = false
	r:pose(r.home * CFrame.new(0, -6, 0), 0.05)
	Dealer.perform("slam", at)
	task.delay(math.max(0, at + Dealer.SLAM_KEYS.throw - now()), function()
		TableFx.sound("swordslash.wav", 0.5, 0.6)
	end)
	-- From across the table: him, his arms and the spot where the wheel lands, until just
	-- after it has hit.
	RoomCamera.setShot({
		get = function()
			local root = Dealer.root()
			if not root then
				return (wheelView(r.home.Position, 1))
			end
			local look = root.CFrame.LookVector
			return CFrame.lookAt(
				root.Position + look * 15.5 + root.CFrame.RightVector * 2.4 + Vector3.new(0, 3.6, 0),
				root.Position + look * 2.2 + Vector3.new(0, 1.7, 0)
			)
		end,
		fov = 46,
		ease = 7,
	})
end

---------------------------------------------------------------- rounds

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Where a ball is drawn: on the rim until it brakes, then dropping into its lane.
local function ballAt(r: BallWheel.Rig, ball: StopTheBall.Ball, angle: number): Vector3
	local f = if ball.braked then smooth(ball.age / StopTheBall.DROP) else 0
	return r:point(
		angle,
		W.rim + (W.lanes[ball.lane] - W.rim) * f,
		W.rimHeight + (W.laneHeight - W.rimHeight) * f + math.sin(f * math.pi) * 0.12
	)
end

-- Changes the round (`change`) while keeping every ball where it is on screen; the
-- difference then fades in roundFrame.
local function withGlide(current: StopTheBall.Round, change: () -> ())
	local before = {}
	for _, ball in current.balls do
		before[ball.index] = ball.angle + (glide[ball.index] or 0)
	end
	change()
	for _, ball in current.balls do
		local gap = StopTheBall.wrap(before[ball.index] - ball.angle)
		glide[ball.index] = if math.abs(gap) > 1e-4 then gap else nil :: any
	end
end

local function startRound(params: StopTheBall.Params)
	round = StopTheBall.newRound(params)
	-- Joined after the round ended: everything has already come to rest.
	roundAt = if state.phase == "round" then state.at else state.at - 60
	glide = {}
	flying = {}
	lastBump = -1
	lastCount = 99
	sweep = 0
	local r = rig
	if r then
		r:dropBalls()
	end
	followWheel()
end

local function press()
	local current = round
	local me = myIndex()
	if not (current and me and state and state.phase == "round") then
		return
	end
	local tick = math.floor((now() - roundAt) / TICK)
	if StopTheBall.brake(current, me, tick) then
		NetClient.fire("Ball_Press", current.params.number, tick)
		TableFx.sound("clickfast.wav", 0.8, 0.8)
	end
end

local function roundFrame(r: BallWheel.Rig, current: StopTheBall.Round, dt: number)
	local params = current.params
	local t = now() - roundAt
	local clock = os.clock()
	if t >= 0 then
		StopTheBall.advance(current, math.floor(t / TICK))
	end
	local fade = math.exp(-dt * 10)
	for k, ball in current.balls do
		local angle = ball.angle
		if t < 0 then
			angle += params.dir * params.speed * t
		end
		local extra = (glide[ball.index] or 0) * fade
		glide[ball.index] = extra
		if not flying[ball.index] then
			-- Before the round the balls are thrown in one after another.
			local shown = t > -StopTheBall.READY + 0.12 * k
			r:setBall(ball.index, if shown then ballAt(r, ball, angle + extra) else nil)
			r:setTrail(ball.index, shown and math.abs(ball.speed) > 0.6)
		end
	end
	r:setMine(myIndex())
	-- The target goes dark in a Lights out round, until everyone has stopped.
	local dark = params.twist == "dark" and t > StopTheBall.DARK_AFTER and not current.done
	r:setTarget(if dark then nil else StopTheBall.targetAt(params, t))
	-- Where to tap: all through the first round, and after that while the balls are thrown
	-- in, so everyone sees how far a ball slides before each round.
	local showLine = if params.number == 1 then t < StopTheBall.WINDOW else t < 0
	r:setBrakeLine(if showLine then StopTheBall.targetAt(params, t) - params.dir * params.slide else nil)
	r:setLights(true, clock, if params.twist == "fast" then 8 else 4)
	for _, bump in current.bumps do
		if bump.tick > lastBump then
			lastBump = bump.tick
			TableFx.sound("snap.mp3", math.clamp(bump.force * 0.5, 0.15, 0.7), 1.3 + math.random() * 0.3)
			if bump.force > 0.6 then
				TableFx.sparkle(
					r:setBall(bump.hit, r:setBall(bump.hit, nil).Position),
					6,
					Theme.Color.GoldSoft
				)
			end
		end
	end
	-- 3, 2, 1, GO
	local count = math.ceil(-t)
	if count < lastCount then
		lastCount = count
		if count >= 0 and count <= 3 then
			BallHud.pop(if count == 0 then "GO!" else tostring(count), Theme.Color.GoldSoft)
			TableFx.sound("electronicpingshort.wav", 0.35, if count == 0 then 1.6 else 1)
		end
	end
	-- In on the target when the balls have stopped, back out as the losers fly off.
	local close = current.done and (state.phase == "round" or now() - state.at < 1.6)
	local goal = if close then 1 else 0
	sweep += (goal - sweep) * (1 - math.exp(-dt * 2.5))
end

-- A knocked-out ball pops off the wheel towards its player.
local function throwOut(r: BallWheel.Rig, index: number, delay: number)
	flying[index] = true
	local entry = state.players[index]
	local area = marker(`CardArea_{entry.seat}`)
	task.delay(delay, function()
		if rig ~= r or not flying[index] then
			return
		end
		local ball = r:setBall(index, nil)
		local from = ball.Position
		local goal = if area then area.Position else from + Vector3.new(0, 2, 0)
		r:setBall(index, from)
		r:setTrail(index, true)
		TableFx.sparkle(ball, 16, ball.Color)
		TableFx.sound("swoosh.wav", 0.5, 1)
		local value = Instance.new("NumberValue")
		value.Changed:Connect(function(f)
			ball.Position = from:Lerp(goal, f) + Vector3.new(0, math.sin(f * math.pi) * 2.6, 0)
			ball.Transparency = math.clamp((f - 0.75) * 4, 0, 1)
		end)
		local tween = TweenService:Create(value, TweenInfo.new(0.8, Enum.EasingStyle.Sine), { Value = 1 })
		tween:Play()
		tween.Completed:Once(function()
			value:Destroy()
			if flying[index] then
				r:setBall(index, nil)
			end
		end)
	end)
end

local function showResult(r: BallWheel.Rig)
	for k, index in state.lost do
		throwOut(r, index, 1.7 + k * 0.3)
	end
	local best = state.rank[1]
	if best.index == myIndex() and StopTheBall.cm(best.off) < StopTheBall.PERFECT_CM then
		BallHud.pop("PERFECT!", Theme.Color.GoldSoft)
	end
end

-- The House Prize flies to the winner, chip by chip, while the dealer claps.
local function celebrate(r: BallWheel.Rig)
	local entry = state.players[state.winner]
	local area = marker(`CardArea_{entry.seat}`)
	if not area then
		return
	end
	local root = Dealer.root()
	if root then
		local rel = root.CFrame:PointToObjectSpace(area.Position)
		local yaw = math.clamp(math.deg(math.atan2(-rel.X, -rel.Z)), -70, 70)
		Dealer.perform("clap", now() + 1, { yaw = yaw })
	end
	task.wait(2.2)
	if rig ~= r then
		return
	end
	setWheelShot(3, function()
		return wheelView(r.home.Position:Lerp(area.Position, 0.55), 0.85)
	end)
	local top = area.Position + Vector3.new(0, area.Size.Y / 2, 0)
	for i, chip in r:setPrize(PRIZE_CHIPS) do
		task.delay(i * 0.11, function()
			local from = chip.Position
			local goal = top + Vector3.new(0, 0.07 + i * 0.14, 0)
			local value = Instance.new("NumberValue")
			value.Changed:Connect(function(f)
				chip.CFrame = CFrame.new(from:Lerp(goal, f) + Vector3.new(0, math.sin(f * math.pi) * 2.2, 0))
					* CFrame.Angles(f * math.pi * 4, 0, math.rad(90))
			end)
			local tween = TweenService:Create(value, TweenInfo.new(0.6, Enum.EasingStyle.Sine), { Value = 1 })
			tween:Play()
			tween.Completed:Once(function()
				value:Destroy()
				TableFx.sound("clickfast.wav", 0.5, 1 + i * 0.05)
				TableFx.sparkle(chip, 8, Theme.Color.GoldSoft)
			end)
		end)
	end
end

---------------------------------------------------------------- wiring

local function clear()
	if rig then
		rig:destroy()
		rig = nil
		RoomCamera.setShot(nil)
		ChipStacks.setAway(false)
		showLamps(true)
	end
	round = nil
	folder:ClearAllChildren()
end

local function onState(new: any)
	if type(new) ~= "table" then
		return
	end
	local before = state
	state = if new.active then new else nil
	if not state then
		clear()
		BallHud.render(nil, nil, nil)
		return
	end
	local fresh = before == nil
	if state.phase == "slam" then
		if fresh then
			startSlam(state.at)
		end
	else
		local r = makeRig()
		if not r then
			return
		end
		if not landed then
			-- Joined in the middle of a match: the wheel is simply there.
			landed = true
			r:pose(r.home, 1)
			r:setPrize(PRIZE_CHIPS)
			ChipStacks.setAway(true)
		end
		if not round or round.params.number ~= state.number then
			startRound(state.params)
		end
		local current = round :: StopTheBall.Round
		for _, b in state.brakes do
			withGlide(current, function()
				StopTheBall.correct(current, b.index, b.tick)
			end)
		end
		if state.phase ~= (before and before.phase) then
			if state.phase == "result" then
				showResult(r)
			elseif state.phase == "over" then
				showResult(r)
				task.spawn(celebrate, r)
			end
		end
	end
	BallHud.render(state, round, myIndex())
end

local function onBrake(data: any)
	local current = round
	if type(data) ~= "table" or not current or current.params.number ~= data.round then
		return
	end
	withGlide(current, function()
		StopTheBall.correct(current, data.index, data.tick)
	end)
end

function StopTheBallTable.start(roomMap: Instance)
	map = roomMap
	folder = Instance.new("Folder")
	folder.Name = "HR_StopTheBall"
	folder.Parent = workspace
	BallHud.start(press, function(twist: string)
		NetClient.fire("Ball_Pick", twist)
	end)
	NetClient.on("Ball_State", onState)
	NetClient.on("Ball_Brake", onBrake)
	RunService.RenderStepped:Connect(function(dt)
		local r = rig
		if not (r and state) then
			return
		end
		if state.phase == "slam" then
			slamFrame(r, now() - state.at)
			if landed then
				r:setLights(true, os.clock(), 6)
			end
		elseif round then
			roundFrame(r, round, dt)
			BallHud.step(state, round, myIndex(), now() - roundAt)
		end
	end)
end

return StopTheBallTable
