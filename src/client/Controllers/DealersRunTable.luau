--!strict
-- Dealer's Run in the 3D room: the cards the dealer turns, the pile of chips behind them, and
-- at each seat the face-down pick, the chips won so far and a lamp that says whether that
-- player is still in. Draws only what the server sends (Run_State).
--
-- The server sends a card the moment the dealer turns it, so everything that would give it
-- away (the pile, the lamps, the words on the HUD) waits until the card is face up here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local DealersRun = require(ReplicatedStorage.Shared.Games.DealersRun)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local RunHud = require(script.Parent.Parent.UI.Screens.RunHud)
local Dealer = require(script.Parent.DealerController)
local DealerDeck = require(script.Parent.DealerDeck)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableKit = require(script.Parent.TableKit)

local DealersRunTable = {}

local CARD = Vector3.new(1.5, 0.03, 2.1) -- a card in the middle
local DEALT = 1 / 3 -- how big a card still is in the dealer's hand
local PER_ROW = 6
local HEAP_TOWERS = 5
local HEAP_VALUE = 40 -- points for each chip in the pile
local HEAP_MOST = 45
local DEAL_STEP = 0.5
local DEAL_RELEASE = 0.35 -- the card leaves the dealer's hand

local STAY = Theme.Color.Purple
local LEAVE = Theme.Color.GoldPressed

type Card = TableKit.Card

local kit = TableKit.new("HR_DealersRun", RunHud.clearArea)
local at, move, sweep, throw, glow = kit.at, kit.move, kit.sweep, TableKit.throw, TableKit.glow
local dealerYaw = TableKit.dealerYaw
local CHIP_H, UPRIGHT = TableKit.CHIP_H, TableKit.UPRIGHT

local state: any = nil
local deck: DealerDeck.Deck? = nil
local row: { Card } = {}
local heap: { BasePart } = {}
local heapLabel: TextLabel? = nil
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

---------------------------------------------------------------- the cards

-- In on the cards.
local function watchCards()
	kit.setShot(2.6, function()
		local points = {}
		for _, card in row do
			for _, x in { -1, 1 } do
				table.insert(points, card.at * Vector3.new(x * CARD.X * 1.2, 0, CARD.Z))
				table.insert(points, card.at * Vector3.new(x * CARD.X * 1.2, 0.6, -CARD.Z))
			end
		end
		return points
	end)
end

-- How big the cards are drawn with `count` of them out: bigger while there are few.
local function rowScale(count: number): number
	return math.clamp(6.2 / count, 1, 1.6)
end

-- Where card `i` of `count` lies: rows of six, seven only when all twelve numbers are out.
local function rowSlot(i: number, count: number): CFrame
	local per = if count > PER_ROW * 2 then PER_ROW + 1 else PER_ROW
	local line, rows = (i - 1) // per, math.ceil(count / per)
	local across = math.min(per, count - line * per)
	local gap = CARD.X * rowScale(count) * (if per > PER_ROW then 1.04 else 1.1)
	local x = ((i - 1) % per - (across - 1) / 2) * gap
	local z = if rows == 1 then 0.4 else -1.05 + line * CARD.Z * 1.08
	return kit.spot(x, CARD.Y / 2 + 0.01, z)
end

local function newRowCard(value: number, from: CFrame): Card
	local scale = kit.stage().scale
	local card = kit.newCard(CARD * Vector3.new(scale, 1, scale), from)
	TableKit.showFace(card, function(holder)
		PlayingCard.number(holder, value)
	end)
	return card
end

---------------------------------------------------------------- chips

-- Chip `i` of the pile behind the cards: a row of towers, the middle one first.
local function heapSlot(i: number): CFrame
	local k = (i - 1) % HEAP_TOWERS
	local x = math.ceil(k / 2) * (if k % 2 == 0 then 1 else -1) * 0.92
	local level = (i - 1) // HEAP_TOWERS
	return kit.spot(x, CHIP_H / 2 + level * CHIP_H, -3.75 + math.abs(x) * 0.22) * UPRIGHT
end

local function heapCount(points: number): number
	return math.min(math.ceil(points / HEAP_VALUE), HEAP_MOST)
end

local function labelHeap(points: number)
	if heapLabel then
		heapLabel.Text = if points > 0 then tostring(points) else ""
	end
end

-- Grows (chips drop on) or shrinks the pile to match `points`.
local function setHeap(points: number, animate: boolean)
	local want = heapCount(points)
	while #heap > want do
		(table.remove(heap) :: BasePart):Destroy()
	end
	local first = #heap
	for i = first + 1, want do
		local goal = heapSlot(i)
		local chip =
			kit.newChip(0, if animate then goal + Vector3.new(0, 1.6 + (i - first) * 0.12, 0) else goal)
		heap[i] = chip
		if animate then
			TweenService:Create(
				chip,
				TweenInfo.new(0.25 + (i - first) * 0.025, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = goal }
			):Play()
		end
	end
	if animate and want > first then
		task.delay(0.3, Sfx.play, "chipClatter", { at = heapSlot(1).Position, volume = 0.7 })
	end
	labelHeap(points)
end

-- The lamp at a player's place: gold while they are in the run, dark once they are out.
local function lightSeats()
	for i, p in state.players do
		kit.light(i, if p.live then Theme.Color.Gold elseif p.caught then Theme.Color.Danger else nil)
	end
end

---------------------------------------------------------------- phases

local function render(revealed: boolean)
	RunHud.render(state, myIndex(), revealed)
end

local function onShuffle()
	for i, card in row do
		sweep(card, i * 0.03)
	end
	row = {}
	kit.clearPicks()
	setHeap(0, false)
	lightSeats()
	deck = deck or DealerDeck.new(kit.folder)
	if deck then
		deck:shuffle(state.at)
	end
	if state.number == 1 then
		kit.openOnDealer(2.5)
	else
		kit.watchTable()
	end
	render(true)
end

-- Slides the cards already out into their places for a row of `count`.
local function makeRoom(count: number)
	for i, card in row do
		move(card, 0.3, { to = rowSlot(i, count), scale = rowScale(count) })
	end
end

-- Deals one card face down and turns it over at `turnAt`.
local function dealCard(value: number, slot: number, turnAt: number, turned: number): Card
	makeRoom(slot)
	local goal = rowSlot(slot, slot)
	Dealer.perform("deal", state.at, { step = DEAL_STEP, yaws = { dealerYaw(goal.Position) } })
	local card = newRowCard(value, goal)
	card.part.Parent = nil -- until it leaves his hand
	at(DEAL_RELEASE, function()
		local from = if deck then deck:hand() else (kit.stage().frame * Vector3.new(0, 1.5, -7))
		card.at = CFrame.new(from) * goal.Rotation
		card.scale = DEALT
		TableKit.place(card)
		card.part.Parent = kit.folder
		move(card, DealersRun.LAND - DEAL_RELEASE, { to = goal, scale = rowScale(slot), hop = 0.7 })
		Sfx.play("cardDeal", { at = from })
	end)
	at(turnAt, function()
		move(card, turned - turnAt, { turn = 0, hop = 0.25 })
		Sfx.play("cardDeal", { at = goal.Position, volume = 1.3, speed = 0.85 })
	end)
	return card
end

local function caught(card: Card)
	local flip = state.flip
	glow(row[flip.hit].part, Theme.Color.Danger, 0.55)
	glow(card.part, Theme.Color.Danger, 0.55)
	RoomCamera.kick(0.7, 0.5)
	Sfx.play("softThump", { at = card.part.Position })
	TableFx.sparkle(card.part, 30, Theme.Color.Danger)
	lightSeats()
	-- The pile goes back to the house.
	labelHeap(0)
	for i, chip in heap do
		task.delay(0.5 + i * 0.012, function()
			if chip.Parent then
				throw(chip, kit.spot(0, 0.2, -7) * UPRIGHT, 0.5, 0.6, function()
					chip:Destroy()
				end)
			end
		end)
	end
	if #heap > 0 then
		task.delay(0.6, Sfx.play, "chipClatter", { at = heapSlot(1).Position })
	end
	heap = {}
	kit.watchTable(5)
end

local function onFlip()
	local flip = state.flip
	local from, turned = DealersRun.turnTimes(flip.risk)
	local tension = DealersRun.tension(flip.risk)
	kit.clearPicks()
	setHeap(flip.before, false)
	local card = dealCard(flip.card, #state.out, from, turned)
	row[#state.out] = card
	if tension > 0.25 then
		at(DealersRun.LAND * 0.5, watchCards)
		for beat = 0, math.floor((from - 0.3) / 0.42) do
			at(0.3 + beat * 0.42, function()
				Sfx.play("heartbeat", { volume = 0.5 + tension * 0.5 })
			end)
		end
	else
		kit.watchTable()
	end
	render(false)
	at(turned, function()
		if flip.hit then
			caught(card)
		else
			TableFx.sparkle(card.part, 8 + #state.out * 3, Theme.Color.GoldSoft)
			Sfx.play("chipClatter", { at = card.part.Position, volume = 0.5 })
			setHeap(state.pile, true)
			task.delay(0.35, function()
				if kit.isOpen() and state and state.phase == "flip" then
					kit.watchTable()
				end
			end)
		end
		render(true)
	end)
end

local function onShow()
	local show = state.show
	for _, pick in show.picks do
		kit.layPick(pick.index, state.players[pick.index].id) -- whoever ran out of time stays
	end
	render(false)
	at(0.35, function()
		for _, pick in show.picks do
			local seat = kit.seat(pick.index)
			local card = seat and seat.pick
			if card then
				TableKit.showFace(card, function(holder, look)
					PlayingCard.word(
						holder,
						if pick.leave then "LEAVE" else "STAY",
						if pick.leave then LEAVE else STAY,
						look
					)
				end)
				move(card, 0.35, { turn = 0, scale = 1.15, hop = 0.35 })
			end
		end
		Sfx.play("cardShuffle", { at = kit.stage().frame.Position })
	end)
	at(0.8, function()
		render(true)
		lightSeats()
		local leavers = #show.left
		if leavers == 0 then
			Sfx.play("softThump", { volume = 0.5 })
			return
		end
		-- Hand the pile round, chip by chip, until what is left matches the points left.
		local keep = heapCount(state.pile)
		local shares: { { BasePart } } = {}
		for k = 1, leavers do
			shares[k] = {}
		end
		local k = 0
		while #heap > keep do
			local chip = table.remove(heap) :: BasePart
			k = k % leavers + 1
			table.insert(shares[k], chip)
		end
		labelHeap(state.pile)
		for n, index in show.left do
			local seat = kit.seat(index)
			if seat and seat.pick then
				glow(seat.pick.part, Theme.Color.GoldSoft, 0.8)
			end
			if show.each > 0 then
				kit.pay(index, state.players[index].score, show.each, shares[n])
			end
		end
		if leavers == 1 and show.each > 0 then
			local seat = kit.seat(show.left[1])
			if seat then
				local area = seat.area
				TableFx.sparkle(area, 40, Theme.Color.GoldSoft)
				Sfx.win(area)
				Dealer.perform("point", now(), { yaw = dealerYaw(area.Position) })
			end
		end
	end)
end

-- Everyone got out: turn the card they got away from.
local function onSafe()
	local show = state.show
	kit.clearPicks()
	setHeap(0, false)
	local turned = DealersRun.LAND + 0.3
	local card = dealCard(show.next, #row + 1, DealersRun.LAND, turned)
	table.insert(row, card)
	render(false)
	at(turned, function()
		glow(card.part, if show.repeats then Theme.Color.Danger else Theme.Color.PurpleSoft, 0.7)
		if show.repeats then
			glow(row[table.find(state.out, show.next) :: number].part, Theme.Color.Danger, 0.7)
		end
		render(true)
	end)
end

local function onOver()
	for i, card in row do
		sweep(card, i * 0.03)
	end
	row = {}
	kit.clearPicks()
	setHeap(0, false)
	render(true)
	kit.celebrate(state.winner)
end

---------------------------------------------------------------- wiring

local function clear()
	if deck then
		deck:destroy()
		deck = nil
	end
	row, heap = {}, {}
	heapLabel = nil
	kit.close()
end

-- Puts everything on the table as it stands before this phase plays.
local function setUp()
	heapLabel = kit.sign(kit.spot(0, 1.75, -3.75).Position, 1.15)
	lightSeats()
	local shown = #state.out
	if state.phase == "flip" then
		shown -= 1 -- the newest one is still to be dealt
	end
	for i = 1, if state.phase == "shuffle" then 0 else shown do
		local card = newRowCard(state.out[i], rowSlot(i, shown))
		card.turn, card.scale = 0, rowScale(shown)
		TableKit.place(card)
		row[i] = card
	end
	if state.phase == "pick" then
		setHeap(state.pile, false)
	elseif state.phase == "show" then
		setHeap(state.show.before, false)
	end
	for i, p in state.players do
		kit.setBank(i, p.score)
	end
	kit.watchTable()
end

local PHASES = {
	shuffle = onShuffle,
	flip = onFlip,
	show = onShow,
	safe = onSafe,
	over = onOver,
	pick = function()
		kit.watchTable()
		render(true)
	end,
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
			RunHud.render(nil, nil, true)
		end
		return
	end
	if not kit.isOpen() then
		if not kit.open(state.players) then
			return
		end
		setUp()
	end
	if not before or before.at ~= state.at then
		kit.phase(state.at)
		PHASES[state.phase]()
	else
		-- The same phase: someone picked, or a seat changed hands.
		RunHud.render(state, myIndex(), nil)
	end
	if state.phase == "pick" then
		for i, p in state.players do
			if p.locked then
				kit.layPick(i, p.id)
			end
		end
	end
end

function DealersRunTable.start(roomMap: Instance)
	kit.start(roomMap)
	RunHud.start(function(leave: boolean)
		NetClient.fire("Run_Pick", state.turn, leave)
	end)
	NetClient.on("Run_State", onState)
	RunService.RenderStepped:Connect(function()
		if kit.isOpen() and state then
			kit.step()
			RunHud.step(now() - state.at)
		end
	end)
end

return DealersRunTable
