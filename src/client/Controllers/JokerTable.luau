--!strict
-- Don't Get the Joker in the 3D room: everyone's cards in a row in front of them, face down,
-- a mountain of chips in the middle, and lamps for who pulls (gold) and from whom (purple).
-- When it's your turn the camera goes in on the player you pull from. Draws only what the
-- server sends (Joker_State), so nothing here knows what a face-down card is.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Joker = require(ReplicatedStorage.Shared.Games.Joker)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local JokerHud = require(script.Parent.Parent.UI.Screens.JokerHud)
local Viewport = require(script.Parent.Parent.UI.Core.Viewport)
local Dealer = require(script.Parent.DealerController)
local DealerDeck = require(script.Parent.DealerDeck)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableKit = require(script.Parent.TableKit)

local JokerTable = {}

local CARD = Vector3.new(0.86, 0.03, 1.2)
local HAND_WIDTH = 2.7 -- studs a hand may take up
local HAND_STEP = 0.66 -- the most between two of its cards
local HAND_IN = 0.8 -- from the edge of a player's place towards the middle
local PUSHED = 0.62 -- how far a card that is pushed up slides out
local MIDDLE = -0.5 -- the mountain's, towards the dealer
local TOWER_GAP = 0.95
local CHIPS_FULL = 110 -- in the mountain at the start of a round
local PAIR_IN = 2.5 -- where a pair is laid down, from the edge of a player's place
local PAIR_SIZE = 1.9
local JOKER_SIZE = 3
local DEAL_FROM = 1.1 -- the first card leaves the dealer
local OPENING = 2.7 -- the same in the first round, after he has shuffled
local DEAL_LAST = 1.9 -- time for all the cards
local MEET = 0.42 -- a pulled card reaches the one it pairs with
local PAID = 0.85

local kit = TableKit.new("HR_Joker", JokerHud.clearArea)
local CHIP_H, UPRIGHT = TableKit.CHIP_H, TableKit.UPRIGHT

local state: any = nil
local hands: { [number]: { TableKit.Card } } = {}
local mountain: { BasePart } = {}
local sign: TextLabel? = nil
local deck: DealerDeck.Deck? = nil
local reachedFor: TableKit.Card? = nil -- the card with a light round it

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

local function render(newPhase: boolean)
	JokerHud.render(state, myIndex(), newPhase)
end

-- What this turn pays player `index` for getting out.
local function outBonus(index: number): number
	for _, out in state.flip.outs do
		if out.who == index then
			return out.won
		end
	end
	return 0
end

---------------------------------------------------------------- the mountain

-- Nineteen towers: one in the middle, a ring of six and a ring of twelve.
local TOWERS: { Vector2 } = { Vector2.zero }
for ring = 1, 2 do
	for i = 0, ring * 6 - 1 do
		local a = i / (ring * 6) * math.pi * 2 + ring * 0.2
		table.insert(TOWERS, Vector2.new(math.cos(a), math.sin(a)) * ring * TOWER_GAP)
	end
end

-- Chip by chip from the bottom up, with fewer towers in every few layers, so that it stands
-- like a mountain however many are left.
local SLOTS: { Vector3 } = {}
do
	local level = 0
	while #SLOTS < CHIPS_FULL do
		local towers = if level < 4 then 19 elseif level < 8 then 7 else 1
		for k = 1, towers do
			table.insert(SLOTS, Vector3.new(TOWERS[k].X, level, TOWERS[k].Y))
		end
		level += 1
	end
end

local function chipSlot(i: number): CFrame
	local slot = SLOTS[i]
	return kit.spot(slot.X, CHIP_H / 2 + slot.Y * CHIP_H + 0.03, MIDDLE + slot.Z) * UPRIGHT
end

-- How many chips stand for `points` of this round's mountain.
local function chipCount(points: number): number
	return math.ceil(points / math.max(state.full, 1) * CHIPS_FULL)
end

local function label(points: number)
	if sign then
		sign.Text = if points > 0 then tostring(points) else ""
	end
end

-- Makes the mountain as big as `points`; with `drop` the new chips rain down on it.
local function setMountain(points: number, drop: boolean)
	local want = chipCount(points)
	while #mountain > want do
		(table.remove(mountain) :: BasePart):Destroy()
	end
	local first = #mountain
	for i = first + 1, want do
		local goal = chipSlot(i)
		local chip = kit.newChip(0, if drop then goal + Vector3.new(0, 2 + (i - first) * 0.05, 0) else goal)
		mountain[i] = chip
		if drop then
			TweenService:Create(
				chip,
				TweenInfo.new(0.3 + (i - first) * 0.007, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = goal }
			):Play()
		end
	end
	if drop and want > first then
		task.delay(0.35, Sfx.play, "chipClatter", { at = chipSlot(1).Position })
		task.delay(0.8, Sfx.play, "chipClatter", { at = chipSlot(1).Position, volume = 0.7 })
	end
	label(points)
end

---------------------------------------------------------------- hands

-- `depth`: studs from the edge of a player's place towards the middle.
local function before(area: BasePart, x: number, depth: number, y: number): Vector3
	return area.CFrame * Vector3.new(x, area.Size.Y / 2 + y, -area.Size.Z / 2 - depth)
end

-- Where card `k` of `count` lies. Each one a hair higher than the last, as they overlap.
local function handSlot(area: BasePart, k: number, count: number, pushed: boolean): CFrame
	local step = math.min(HAND_STEP, (HAND_WIDTH - CARD.X) / math.max(count - 1, 1))
	local x = (k - (count + 1) / 2) * step
	local at = before(area, x, HAND_IN + (if pushed then PUSHED else 0), 0.02 + k * 0.02)
	return CFrame.new(at) * area.CFrame.Rotation
end

local function light(card: TableKit.Card?)
	if reachedFor and reachedFor ~= card and reachedFor.part.Parent then
		local glow = reachedFor.part:FindFirstChildOfClass("Highlight")
		if glow then
			glow:Destroy()
		end
	end
	if card and card ~= reachedFor then
		TableKit.glow(card.part, Theme.Color.DangerSoft, 0.75)
	end
	reachedFor = card
end

-- Moves a player's cards to where they belong, with the one pushed up and the one the other
-- player reaches for.
local function layHand(index: number, time: number)
	local seat, hand = kit.seat(index), hands[index]
	if not (seat and hand) then
		return
	end
	local target = state.phase == "pull" and state.from == index
	for k, card in hand do
		TableKit.give(card, state.players[index].id) -- one that was pulled mustn't stand out
		kit.move(card, time, { to = handSlot(seat.area, k, #hand, target and state.lift == k) })
	end
	if target then
		light(if state.hover then hand[state.hover] else nil)
	end
end

-- The cards come together and are laid out again, so nobody can follow one of them.
local function gather(index: number)
	local seat, hand = kit.seat(index), hands[index]
	if not (seat and hand) then
		return
	end
	local middle = handSlot(seat.area, 1, 1, false)
	for _, card in hand do
		kit.move(card, 0.16, { to = middle })
	end
	Sfx.play("cardShuffle", { at = middle.Position, volume = 0.6 })
	task.delay(0.2, function()
		if state and hands[index] == hand then
			layHand(index, 0.18)
		end
	end)
end

local function newCard(from: CFrame, index: number): TableKit.Card
	return kit.newCard(CARD, from, state.players[index].id)
end

-- Gives everyone as many cards as they hold, without any show.
local function setHands()
	for i, p in state.players do
		local seat = kit.seat(i)
		local hand = hands[i] or {}
		hands[i] = hand
		while #hand > p.cards do
			kit.drop(table.remove(hand) :: TableKit.Card)
		end
		while seat and #hand < p.cards do
			table.insert(hand, newCard(handSlot(seat.area, #hand + 1, p.cards, false), i))
		end
	end
end

local function clearHands()
	light(nil)
	for _, hand in hands do
		for k, card in hand do
			kit.sweep(card, k * 0.02)
		end
	end
	hands = {}
end

---------------------------------------------------------------- phases

local function lightSeats()
	for i in state.players do
		kit.light(
			i,
			if state.phase ~= "pull"
				then nil
				elseif state.to == i then Theme.Color.Gold
				elseif state.from == i then Theme.Color.PurpleBright
				else nil
		)
	end
end

-- From over the table at the player I pull from: their face and their cards.
local function watchPlayer(index: number)
	local seat = kit.seat(index)
	if not seat then
		return
	end
	local area = seat.area
	local high = if Viewport.isPhone() then 0.5 else 1 -- the hand takes up more of a phone's screen
	RoomCamera.setShot({
		get = function()
			return CFrame.lookAt(
				before(area, 0, 6.4, 4.4),
				area.CFrame * Vector3.new(0, high, area.Size.Z / 2 - 0.4)
			)
		end,
		fov = 54,
		ease = 4,
	})
end

local function onDeal()
	clearHands()
	lightSeats()
	local from = DEAL_FROM
	if state.number == 1 then
		from = OPENING
		deck = deck or DealerDeck.new(kit.folder)
		if deck then
			deck:shuffle(state.at)
		end
		kit.openOnDealer(OPENING - 0.3)
	else
		kit.watchTable()
	end
	render(true)
	kit.at(from - 0.6, function()
		setMountain(state.mountain, true)
	end)
	-- Round the table, a card each time.
	local order = {}
	for round = 1, Joker.MAX_HAND do
		for i, p in state.players do
			if round <= p.cards and kit.seat(i) then
				table.insert(order, { player = i, slot = round, of = p.cards })
			end
		end
	end
	local step = DEAL_LAST / math.max(#order, 1)
	local yaws = {}
	for n = 1, #order, 3 do
		local seat = kit.seat(order[n].player) :: TableKit.Seat
		table.insert(yaws, TableKit.dealerYaw(seat.area.Position))
	end
	Dealer.perform("deal", state.at + from - 0.2, { step = step * 3, yaws = yaws })
	for n, deal in order do
		kit.at(from + n * step, function()
			local seat = kit.seat(deal.player)
			if not seat then
				return
			end
			local goal = handSlot(seat.area, deal.slot, deal.of, false)
			local hand = if deck then deck:hand() else kit.spot(0, 1.5, -7).Position
			local card = newCard(CFrame.new(hand) * goal.Rotation, deal.player)
			hands[deal.player] = hands[deal.player] or {}
			hands[deal.player][deal.slot] = card
			kit.move(card, 0.32, { to = goal, hop = 0.6 })
			Sfx.play("cardDeal", { at = goal.Position, volume = 0.6 })
		end)
	end
	kit.at(from + DEAL_LAST + 0.4, JokerHud.reveal)
end

local function onPull()
	setHands()
	setMountain(state.mountain, false)
	lightSeats()
	for i in state.players do
		layHand(i, 0.2)
	end
	if state.to == myIndex() then
		watchPlayer(state.from)
		Sfx.play("softThump", { volume = 0.5 })
	else
		kit.watchTable()
	end
	render(true)
end

-- The two cards of a pair turn over in front of the player and are paid from the mountain.
local function showPair(pulled: TableKit.Card, own: TableKit.Card, area: BasePart)
	local flip = state.flip
	local frame = kit.stage().frame.Rotation
	local middle = before(area, 0, PAIR_IN, 0.05)
	local across = frame.RightVector * CARD.X * PAIR_SIZE * 0.53
	for k, card in { pulled, own } do
		TableKit.give(card, state.players[flip.to].id)
		TableKit.showFace(card, function(holder, look)
			PlayingCard.face(holder, flip.pair[k], look)
		end)
		kit.move(card, MEET, {
			to = CFrame.new(middle + across * (if k == 1 then -1 else 1)) * frame,
			turn = 0,
			scale = PAIR_SIZE,
			hop = 0.8,
		})
	end
	kit.at(MEET, function()
		for _, card in { pulled, own } do
			TableKit.glow(card.part, Theme.Color.GoldSoft, 1)
		end
		TableFx.sparkle(pulled.part, 20, Theme.Color.GoldSoft)
		Sfx.play("cardSnap", { at = pulled.part.Position })
	end)
	kit.at(PAID, function()
		local keep = chipCount(state.mountain)
		local taken = {}
		while #mountain > keep do
			table.insert(taken, table.remove(mountain) :: BasePart)
		end
		label(state.mountain)
		kit.pay(flip.to, state.players[flip.to].score - outBonus(flip.to), flip.won, taken)
		JokerHud.reveal()
	end)
	-- Not tied to this phase, which can end first.
	kit.sweep(pulled, 1.7)
	kit.sweep(own, 1.75)
end

-- Whoever ran out of cards early is paid by the house: chips fly in from the dealer.
local function payOuts()
	local flip = state.flip
	if #flip.outs == 0 then
		return
	end
	kit.at(if flip.pair then Joker.OUT_FROM.pair else Joker.OUT_FROM.card, function()
		for _, out in flip.outs do
			kit.light(out.who, Theme.Color.Success)
			local chips = {}
			for k = 1, math.ceil(out.won / 50) do
				chips[k] = kit.newChip(0, kit.spot(0, 0.2 + k * CHIP_H, -7) * UPRIGHT)
			end
			kit.pay(out.who, state.players[out.who].score, out.won, chips)
		end
		Sfx.play("chipClatter")
		JokerHud.revealOuts()
	end)
end

local function onShow()
	local flip = state.flip
	light(nil)
	lightSeats()
	render(true)
	kit.watchTable(5)
	payOuts()
	local to, from = hands[flip.to], hands[flip.from]
	local seat = kit.seat(flip.to)
	if not (to and from and seat) or not from[flip.slot] then
		setHands() -- we came in halfway
		JokerHud.reveal()
		return
	end
	local card = table.remove(from, flip.slot) :: TableKit.Card
	Sfx.play("cardDeal", { at = card.at.Position, volume = 1.2 })
	layHand(flip.from, 0.25)
	if flip.pair and #to > 0 then
		-- They all look alike, so any of the player's own cards will do.
		local own = table.remove(to, math.random(#to)) :: TableKit.Card
		showPair(card, own, seat.area)
		layHand(flip.to, 0.25)
		return
	end
	table.insert(to, card)
	TableKit.give(card, state.players[flip.to].id)
	kit.move(card, 0.5, { to = handSlot(seat.area, #to, #to, false), hop = 0.8 })
	kit.at(0.55, function()
		JokerHud.reveal()
		if #to > 1 then
			gather(flip.to)
		else
			layHand(flip.to, 0.2)
		end
	end)
end

-- Half of a player's chips go back to the house.
local function takeHalf(index: number, area: BasePart)
	local show = state.show
	kit.float(area, `-{show.lost}`, Theme.Color.DangerSoft)
	local bonus = if table.find(show.right, index) then Joker.CALL else 0
	for k, chip in kit.takeBack(index, state.players[index].score - bonus) do
		task.delay(k * 0.04, function()
			if chip.Parent then
				TableKit.throw(chip, kit.spot(0, 0.2, -7) * UPRIGHT, 0.6, 1.4, function()
					chip:Destroy()
				end)
			end
		end)
	end
	Sfx.play("chipClatter", { at = area })
end

local function onJoker()
	local show = state.show
	setMountain(0, false)
	setHands()
	lightSeats()
	render(true)
	kit.watchTable()
	local seat = kit.seat(show.stuck)
	local card = hands[show.stuck] and hands[show.stuck][1]
	if not (seat and card) then
		JokerHud.reveal()
		return
	end
	kit.move(card, 0.8, {
		to = kit.spot(0, 0.08, MIDDLE),
		scale = JOKER_SIZE,
		hop = 1.4,
	})
	for beat = 0, 2 do
		kit.at(beat * 0.4, function()
			Sfx.play("heartbeat")
		end)
	end
	TableKit.showFace(card, function(holder, look)
		PlayingCard.face(holder, Joker.JOKER, look)
	end)
	kit.at(Joker.TURN_TIME, function()
		kit.move(card, 0.3, { turn = 0, hop = 0.5 })
	end)
	kit.at(Joker.TURN_TIME + 0.3, function()
		TableKit.glow(card.part, Theme.Color.Danger, 0.8)
		TableFx.sparkle(card.part, 40, Theme.Color.PurpleBright)
		TableFx.shockwave(kit.folder, card.part.Position, 6)
		RoomCamera.kick(0.7, 0.5)
		Sfx.play("softThump", { at = card.part.Position, volume = 1.4 })
		kit.light(show.stuck, Theme.Color.Danger)
		Dealer.perform("point", now(), { yaw = TableKit.dealerYaw(seat.area.Position) })
		JokerHud.reveal()
		if show.lost > 0 then
			takeHalf(show.stuck, seat.area)
		end
	end)
	if #show.right > 0 then
		kit.at(Joker.CALLS_FROM, function()
			for _, i in show.right do
				kit.light(i, Theme.Color.Gold)
				kit.pay(i, state.players[i].score, Joker.CALL, {})
			end
			Sfx.play("pluck")
			JokerHud.revealCalls()
		end)
	end
end

local function onOver()
	clearHands()
	setMountain(0, false)
	render(true)
	kit.celebrate(state.winner)
end

---------------------------------------------------------------- wiring

local function clear()
	if deck then
		deck:destroy()
		deck = nil
	end
	hands, mountain = {}, {}
	sign, reachedFor = nil, nil
	kit.close()
end

-- Puts everything on the table as it stands before this phase plays.
local function setUp()
	sign = kit.sign(kit.spot(0, 2.6, MIDDLE).Position, 1)
	for i, p in state.players do
		local new = if state.phase == "show"
			then outBonus(i) + (if state.flip.to == i then state.flip.won else 0)
			elseif state.phase == "joker" then p.got
			else 0
		kit.setBank(i, p.score - new)
	end
	if state.phase == "show" then
		setMountain(state.mountain + state.flip.won, false)
	end
end

local PHASES = { deal = onDeal, pull = onPull, show = onShow, joker = onJoker, over = onOver }

local function onState(new: any)
	if type(new) ~= "table" then
		return
	end
	local old = state
	state = if new.active then new else nil
	if not state then
		if old then
			clear()
			JokerHud.render(nil, nil, false)
		end
		return
	end
	if not kit.isOpen() then
		if not kit.open(state.players) then
			return
		end
		setUp()
		old = nil
	end
	if not old or old.at ~= state.at then
		kit.phase(state.at)
		PHASES[state.phase]()
		return
	end
	-- The same phase: a card was pushed up or reached for, or a seat changed hands.
	render(false)
	if state.phase == "pull" then
		if old.mixes ~= state.mixes then
			light(nil)
			gather(state.from)
		elseif old.lift ~= state.lift or old.hover ~= state.hover then
			layHand(state.from, 0.14)
			Sfx.play("cardDeal", { volume = 0.5 })
		end
	end
end

function JokerTable.start(roomMap: Instance)
	kit.start(roomMap)
	JokerHud.start(function(kind: string, value: number)
		NetClient.fire("Joker_Act", state.turn, kind, value)
	end)
	NetClient.on("Joker_State", onState)
	RunService.RenderStepped:Connect(function()
		if kit.isOpen() and state then
			kit.step()
			JokerHud.step(now() - state.at)
		end
	end)
end

return JokerTable
