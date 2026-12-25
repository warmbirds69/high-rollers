--!strict
-- Meltdown in the 3D room: the reactor (MeltWheel) in the middle of the table with the pile of
-- chips on it, and at each seat the face-down pick, the chips won so far and a lamp that says
-- whether that player is still in. Draws only what the server sends (Melt_State).
--
-- The server sends where the spark stops the moment it starts to run, so everything that would
-- give it away (the pile, the lamps, the words on the HUD) waits until it lies still here.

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

local MIDDLE = -0.3 -- the reactor's, towards the dealer
local TOWERS = 7 -- the pile: one in the middle and six round it
local FIRST_CHIPS = 16 -- in the pile after one spin
local CHIPS_PER_SPIN = 9 -- for as much as the first spin put on it
local CHIPS_MOST = 63
local FLUNG = 26 -- chips that fly about in a meltdown

local kit = TableKit.new("HR_Meltdown", MeltHud.clearArea)
local CHIP_H, UPRIGHT = TableKit.CHIP_H, TableKit.UPRIGHT

local state: any = nil
local wheel: MeltWheel.Wheel? = nil
local heap: { BasePart } = {}
local sign: TextLabel? = nil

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
	return kit.spot(x, MeltWheel.TOP + 0.03 + CHIP_H / 2 + level * CHIP_H, MIDDLE + z) * UPRIGHT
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

-- In on the reactor, or down over the whole table.
local function watchWheel()
	local r = MeltWheel.RADIUS
	local points = {
		kit.spot(-r, 0, MIDDLE).Position,
		kit.spot(r, 0, MIDDLE).Position,
		kit.spot(0, 0, MIDDLE - r).Position,
		kit.spot(0, 0, MIDDLE + r).Position,
		kit.spot(0, 2.4, MIDDLE - 1).Position,
	}
	kit.setShot(2.6, function()
		return points
	end)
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
		TableFx.sound("electronicpingshort.wav", 0.25, 0.55)
	end
end

---------------------------------------------------------------- phases

local function onDeal()
	kit.clearPicks()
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

local function onHit()
	local w = wheel :: MeltWheel.Wheel
	for i = 1, state.slices do
		w:melt(i)
	end
	RoomCamera.kick(1, 0.7)
	Sfx.play("softThump", { at = w.plate, volume = 1.6 })
	TableFx.sound("bass.wav", 0.6, 0.5)
	TableFx.shockwave(kit.folder, w.plate.Position, 9)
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
	kit.at(0.1, watchWheel)
	render(false)
	if flip.risk > 0.25 then
		for beat = 1, math.floor((time - 0.3) / 0.42) do
			kit.at(beat * 0.42, function()
				TableFx.sound("bass.wav", 0.2 + flip.risk * 0.4, 0.65)
			end)
		end
	end
	kit.at(time, function()
		if flip.hit then
			onHit()
			kit.at(time + 0.5, kit.watchTable)
		else
			melt(flip.slice)
			setHeap(state.pile, true)
		end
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
		kit.layPick(pick.index) -- whoever ran out of time stays
	end
	render(false)
	kit.at(0.35, function()
		for _, pick in show.picks do
			local seat = kit.seat(pick.index)
			local card = seat and seat.pick
			if card then
				TableKit.showFace(card, function(holder)
					PlayingCard.word(
						holder,
						if pick.leave then "LEAVE" else "STAY",
						if pick.leave then Theme.Color.GoldPressed else Theme.Color.Purple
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
			TableFx.sound("electronicpingshort.wav", 0.4, 1.5)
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
	kit.celebrate(state.winner)
end

---------------------------------------------------------------- wiring

local function clear()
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
	local w = MeltWheel.new(kit.folder, kit.spot(0, 0, MIDDLE), stage.scale, state.slices)
	wheel = w
	sign = kit.sign(kit.spot(0, 3, MIDDLE - 0.6).Position, 1.1)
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
				kit.layPick(i)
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
