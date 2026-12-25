--!strict
-- Meltdown in the 3D room: the reactor (MeltWheel) in the middle of the table with the pile of
-- chips on it, and at each seat the face-down pick, the chips won so far and a lamp that says
-- whether that player is still in. Draws only what the server sends (Melt_State).
--
-- The server sends where the spark stops the moment it starts to run, so everything that would
-- give it away (the pile, the lamps, the words on the HUD) waits until it lies still here.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local RoomThemes = require(ReplicatedStorage.Shared.Config.RoomThemes)
local Meltdown = require(ReplicatedStorage.Shared.Games.Meltdown)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local MeltHud = require(script.Parent.Parent.UI.Screens.MeltHud)
local Dealer = require(script.Parent.DealerController)
local MeltWheel = require(script.Parent.MeltWheel)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableKit = require(script.Parent.TableKit)

local MeltdownTable = {}

local TOWERS = 7 -- the pile: one in the middle and six round it
local FIRST_CHIPS = 16 -- in the pile after one spin
local CHIPS_PER_SPIN = 9 -- for as much as the first spin put on it
local CHIPS_MOST = 63
local FLUNG = 26 -- chips that fly about in a meltdown
local FUSE = 0.6 -- the whole reactor catches fire before it blows
local CLOSE_UP = 0.62 -- how far the camera goes in on the spark while it creeps to a stop
local NERVOUS = 0.18 -- from this risk on, the pile trembles and the room goes dark

local kit = TableKit.new("HR_Meltdown", MeltHud.clearArea)
local CHIP_H, UPRIGHT = TableKit.CHIP_H, TableKit.UPRIGHT

local state: any = nil
local wheel: MeltWheel.Wheel? = nil
local heap: { BasePart } = {}
local sign: TextLabel? = nil
local mood: ColorCorrectionEffect? = nil

local function now(): number
	return workspace:GetServerTimeNow()
end

local function myIndex(): number?
	if state then
		for i, p in state.players do
			if p.id == Players.LocalPlayer.UserId then
				return i
			end
		end
	end
	return nil
end

-- `revealed`: what this phase brings may be seen.
local function render(revealed: boolean?)
	MeltHud.render(state, myIndex(), revealed)
end

---------------------------------------------------------------- the pile

local function heapSlot(i: number): CFrame
	local tower, level = (i - 1) % TOWERS, (i - 1) // TOWERS
	local x, z = 0, 0
	if tower > 0 then
		local a = tower * math.pi / 3
		x, z = math.cos(a) * 0.95, math.sin(a) * 0.95
	end
	return kit.spot(x, MeltWheel.TOP + CHIP_H / 2 + level * CHIP_H, z) * UPRIGHT
end

local function heapCount(points: number): number
	if points <= 0 then
		return 0
	end
	local first = #state.players * Meltdown.POINTS * (if state.last then 2 else 1)
	return math.min(math.ceil(FIRST_CHIPS + (points / first - 1) * CHIPS_PER_SPIN), CHIPS_MOST)
end

local function label(points: number)
	if sign then
		sign.Text = if points > 0 then tostring(points) else ""
	end
end

-- Makes the pile as big as `points`; with `drop` the new chips fall onto it.
local function setHeap(points: number, drop: boolean)
	local want = math.max(heapCount(points), if points > 0 then 1 else 0)
	while #heap > want do
		(table.remove(heap) :: BasePart):Destroy()
	end
	local first = #heap
	for i = first + 1, want do
		local goal = heapSlot(i)
		local chip = kit.newChip(0, if drop then goal + Vector3.new(0, 1.8 + (i - first) * 0.1, 0) else goal)
		heap[i] = chip
		if drop then
			TweenService:Create(
				chip,
				TweenInfo.new(0.25 + (i - first) * 0.02, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = goal }
			):Play()
		end
	end
	if drop and want > first then
		task.delay(0.3, Sfx.play, "chipClatter", { at = heapSlot(1).Position, volume = 0.7 })
	end
	label(points)
end

-- The pile is blown off the table.
local function fling()
	for i, chip in heap do
		if i > FLUNG then
			chip:Destroy()
			continue
		end
		local from = chip.CFrame
		local a, far = math.random() * math.pi * 2, 4 + math.random() * 6
		local goal = from + Vector3.new(math.cos(a) * far, -3, math.sin(a) * far)
		TableKit.throw(
			chip,
			goal * CFrame.Angles(math.random() * 6, 0, math.random() * 6),
			0.9,
			3 + math.random() * 3,
			function()
				chip:Destroy()
			end
		)
	end
	heap = {}
	label(0)
end

---------------------------------------------------------------- parts

-- In on the reactor; as the spark slows down the camera goes after it.
local function watchSpin(time: number)
	local r = MeltWheel.RADIUS
	local points = {
		kit.spot(-r, 0, 0).Position,
		kit.spot(r, 0, 0).Position,
		kit.spot(0, 0, -r).Position,
		kit.spot(0, 0, r).Position,
		kit.spot(0, 2.4, -1).Position,
	}
	local begun = state.at
	kit.setShot(3, function()
		local w = wheel
		if not w then
			return points
		end
		local f = math.clamp((now() - begun) / time * 2 - 0.7, 0, 1)
		local near = f * f * (3 - 2 * f) * CLOSE_UP
		local out = {}
		for i, point in points do
			out[i] = point:Lerp(w.spark.Position, near)
		end
		return out
	end)
end

-- The room on this screen: darker and redder the bigger the risk; 0 is as it always is.
local function setMood(risk: number, seconds: number)
	if not mood then
		local effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "HR_MeltMood"
		effect.Parent = Lighting
		mood = effect
	end
	local f = math.clamp(risk * 1.6, 0, 1)
	TweenService:Create(mood :: ColorCorrectionEffect, TweenInfo.new(seconds), {
		TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(255, 176, 150), f),
		Brightness = -0.07 * f,
		Contrast = 0.22 * f,
	}):Play()
end

-- The lamp at a player's place: gold while they are in, dark once they are out.
local function lightSeats()
	for i, p in state.players do
		kit.light(i, if p.live then Theme.Color.Gold elseif p.caught then Theme.Color.Danger else nil)
	end
end

local function melt(slice: number)
	local part = wheel and wheel:melt(slice)
	if part then
		TableFx.sparkle(part, 16, RoomThemes.current().wheel.hot)
		Sfx.play("melt", { at = part.Position })
	end
end

---------------------------------------------------------------- phases

local function onDeal()
	kit.clearPicks()
	setMood(0, 0.6)
	setHeap(0, false)
	lightSeats()
	local w = wheel :: MeltWheel.Wheel
	w:cool()
	if state.number == 1 then
		kit.openOnDealer(2)
	else
		kit.watchTable()
	end
	kit.at(if state.number == 1 then 2.6 else 0.8, function()
		melt(state.hot[1])
	end)
	render(true)
end

-- The fire runs both ways round the reactor from the slice the spark is on.
local function lightFuse(time: number)
	local w = wheel :: MeltWheel.Wheel
	local count = state.slices
	w:flare(state.flip.slice, 1.4)
	RoomCamera.kick(0.35, FUSE)
	setMood(1, FUSE)
	for step = 1, count // 2 do
		kit.at(time + FUSE * step / (count // 2 + 1), function()
			for _, side in { -1, 1 } do
				local slice = (state.flip.slice - 1 + side * step) % count + 1
				w:melt(slice)
				w:flare(slice, 1)
			end
		end)
	end
end

-- A pillar of light over the plate, gone in a moment.
local function flash(w: MeltWheel.Wheel)
	local pillar = Instance.new("Part")
	pillar.Name = "Flash"
	pillar.Shape = Enum.PartType.Cylinder
	pillar.Material = Enum.Material.Neon
	pillar.Color = Color3.fromRGB(255, 210, 150)
	pillar.Transparency = 0.25
	pillar.Anchored = true
	pillar.CanCollide = false
	pillar.CanQuery = false
	pillar.CanTouch = false
	pillar.CastShadow = false
	pillar.Size = Vector3.new(0.4, 2, 2)
	pillar.CFrame = kit.spot(0, 0.4, 0) * UPRIGHT
	pillar.Parent = kit.folder
	TweenService:Create(pillar, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(9, 7, 7),
		CFrame = kit.spot(0, 4.6, 0) * UPRIGHT,
		Transparency = 1,
	}):Play()
	task.delay(0.6, function()
		pillar:Destroy()
	end)
	for ring = 0, 2 do
		task.delay(ring * 0.13, function()
			if kit.isOpen() then
				TableFx.shockwave(kit.folder, w.plate.Position, 12 + ring * 5)
			end
		end)
	end
end

local function onHit()
	local w = wheel :: MeltWheel.Wheel
	for i = 1, state.slices do
		w:melt(i)
		w:flare(i, 1)
	end
	RoomCamera.kick(1.3, 1)
	Sfx.play("softThump", { at = w.plate, volume = 0.9 })
	Sfx.play("heartbeat", { volume = 1.3, speed = 0.75 })
	flash(w)
	setMood(0, 1.6)
	TableFx.sparkle(w.plate, 70, RoomThemes.current().wheel.hot)
	TableFx.sparkle(w.spark, 30, Theme.Color.Danger)
	fling()
	lightSeats()
end

local function onSpin()
	local flip = state.flip
	local time = Meltdown.spinTime(flip.risk)
	kit.clearPicks()
	setHeap(flip.before, false)
	local w = wheel :: MeltWheel.Wheel
	w:spin(flip.slice, flip.off, state.at, time)
	kit.at(0.1, function()
		watchSpin(time)
	end)
	render(false)
	if flip.risk > NERVOUS then
		setMood(flip.risk, time * 0.7)
		-- A heartbeat, soft and faster and faster, that makes the pile jump.
		local beat = 0.5
		while beat < time - 0.2 do
			kit.at(beat, function()
				Sfx.play("heartbeat", { volume = 0.5 + flip.risk * 0.5 })
				for i = #heap, math.max(#heap - TOWERS * 2, 1), -1 do
					TableFx.hop(heap[i], 0.25 + flip.risk * 0.6)
				end
			end)
			beat += 0.62 - 0.36 * beat / time
		end
	end
	if flip.hit then
		kit.at(time, function()
			lightFuse(time)
		end)
		kit.at(time + FUSE, function()
			onHit()
			render(true)
		end)
		kit.at(time + FUSE + 0.35, kit.watchTable)
		return
	end
	kit.at(time, function()
		setMood(0, 0.8)
		RoomCamera.kick(0.2 + flip.risk * 0.3, 0.3)
		melt(flip.slice)
		setHeap(state.pile, true)
		render(true)
	end)
end

local function onPick()
	setHeap(state.pile, false)
	kit.watchTable()
	render(true)
end

local function onShow()
	local show = state.show
	for _, pick in show.picks do
		kit.layPick(pick.index, state.players[pick.index].id) -- whoever ran out of time stays
	end
	render(false)
	kit.at(0.35, function()
		for _, pick in show.picks do
			local seat = kit.seat(pick.index)
			local card = seat and seat.pick
			if card then
				TableKit.showFace(card, function(holder, look)
					PlayingCard.word(
						holder,
						if pick.leave then "LEAVE" else "STAY",
						if pick.leave then Theme.Color.GoldPressed else Theme.Color.Purple,
						look
					)
				end)
				kit.move(card, 0.35, { turn = 0, scale = 1.15, hop = 0.35 })
			end
		end
		Sfx.play("cardShuffle", { at = kit.stage().frame.Position })
	end)
	kit.at(Meltdown.SHOWN, function()
		render(true)
		lightSeats()
		local leavers = #show.left
		if leavers == 0 then
			Sfx.play("softThump", { volume = 0.5 })
			return
		end
		-- Hand the pile round, chip by chip, until what is left matches the points left.
		local keep = if state.pile < Meltdown.STEP * leavers then 0 else heapCount(state.pile)
		local shares: { { BasePart } } = table.create(leavers)
		for k = 1, leavers do
			shares[k] = {}
		end
		local k = 0
		while #heap > keep do
			k = k % leavers + 1
			table.insert(shares[k], table.remove(heap) :: BasePart)
		end
		label(if keep > 0 then state.pile else 0)
		for n, index in show.left do
			local seat = kit.seat(index)
			if seat and seat.pick then
				TableKit.glow(seat.pick.part, Theme.Color.GoldSoft, 0.8)
			end
			kit.pay(index, state.players[index].score, show.each, shares[n])
		end
		local seat = kit.seat(show.left[1])
		if leavers == 1 and seat then
			TableFx.sparkle(seat.area, 40, Theme.Color.GoldSoft)
			Sfx.win(seat.area)
			Dealer.perform("point", now(), { yaw = TableKit.dealerYaw(seat.area.Position) })
		end
	end)
	for n, slice in show.melted do
		kit.at(Meltdown.MELT_FROM + (n - 1) * Meltdown.MELT_STEP, function()
			melt(slice)
		end)
	end
end

local function onClear()
	kit.clearPicks()
	setHeap(0, false)
	render(true)
end

local function onOver()
	kit.clearPicks()
	setHeap(0, false)
	if wheel then
		wheel:cool()
	end
	render(true)
	kit.celebrate(state.winner, MeltWheel.TOP)
end

---------------------------------------------------------------- wiring

local function clear()
	if mood then
		mood:Destroy()
		mood = nil
	end
	if wheel then
		wheel:destroy()
		wheel = nil
	end
	heap = {}
	sign = nil
	kit.close()
end

-- Puts everything on the table as it stands before this phase plays.
local function setUp()
	local stage = kit.stage()
	local w = MeltWheel.new(kit.folder, kit.spot(0, 0, 0), stage.scale, state.slices)
	wheel = w
	sign = kit.sign(kit.spot(0, 3, -0.6).Position, 1.1)
	lightSeats()
	local hot = #state.hot
	if state.phase == "deal" then
		hot = 0
	elseif state.phase == "spin" and not state.flip.hit then
		hot -= 1
	elseif state.phase == "show" then
		hot -= #state.show.melted
		setHeap(state.show.before, false)
	end
	for i = 1, hot do
		w:melt(state.hot[i], true)
	end
	for i, p in state.players do
		kit.setBank(i, p.score - (if state.phase == "show" then p.got else 0))
	end
	kit.watchTable()
end

local PHASES = {
	deal = onDeal,
	spin = onSpin,
	pick = onPick,
	show = onShow,
	clear = onClear,
	over = onOver,
}

local function onState(new: any)
	if type(new) ~= "table" then
		return
	end
	local before = state
	state = if new.active then new else nil
	if not state then
		if before then
			clear()
			MeltHud.render(nil, nil, true)
		end
		return
	end
	if not kit.isOpen() then
		if not kit.open(state.players) then
			return
		end
		setUp()
		before = nil
	end
	if not before or before.at ~= state.at then
		kit.phase(state.at)
		PHASES[state.phase]()
	else
		render(nil) -- the same phase: someone picked, or a seat changed hands
	end
	if state.phase == "pick" then
		for i, p in state.players do
			if p.locked then
				kit.layPick(i, p.id)
			end
		end
	end
end

function MeltdownTable.start(roomMap: Instance)
	kit.start(roomMap)
	MeltHud.start(function(leave: boolean)
		NetClient.fire("Melt_Pick", state.turn, leave)
	end)
	NetClient.on("Melt_State", onState)
	RunService.RenderStepped:Connect(function()
		if kit.isOpen() and state then
			kit.step()
			MeltHud.step(now() - state.at)
			local slice = wheel and wheel:step(now())
			if slice and wheel then
				Sfx.play("chipTick", { at = wheel.spark, volume = 0.6 })
			end
		end
	end)
end

return MeltdownTable
