--!strict
-- Hands Off in the 3D room: the piles of chips side by side, each with what it is worth over
-- it, and at each seat the face-down pick, the chips won so far and a lamp for who plays this
-- round. When the picks are shown everyone's card flies to the pile they went for, and the
-- piles are settled one by one, small to big. Draws only what the server sends (Grab_State).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local RoomThemes = require(ReplicatedStorage.Shared.Config.RoomThemes)
local HandsOff = require(ReplicatedStorage.Shared.Games.HandsOff)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local HandsOffHud = require(script.Parent.Parent.UI.Screens.HandsOffHud)
local Viewport = require(script.Parent.Parent.UI.Core.Viewport)
local Dealer = require(script.Parent.DealerController)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableKit = require(script.Parent.TableKit)

local HandsOffTable = {}

local PILE_Z = -2.5 -- how far towards the dealer the piles stand
local PILES_WIDE = 11.6 -- studs the piles share between them
local PILE_GAP = 2.9 -- the most between two of them
local CHIP_VALUE = 10 -- points for each chip in a pile
local CHIPS_MOST = 60 -- in one pile
local TOWERS = 4 -- each pile is this many towers
local PER_ROW = 3 -- cards side by side under a pile
local BIGGEST = 1.9 -- a card when it is alone at a pile
local GROW_AT = 0.45 -- the dealer starts topping the piles up
local GROW_STEP = 0.2
local OPENING = 2.4 -- the same, later: the match opens on the dealer

local kit = TableKit.new("HR_HandsOff", HandsOffHud.clearArea)
local CHIP_H, UPRIGHT = TableKit.CHIP_H, TableKit.UPRIGHT

type Pile = { x: number, chips: { BasePart }, sign: TextLabel, pad: BasePart, cards: { TableKit.Card } }

local state: any = nil
local piles: { Pile } = {}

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

---------------------------------------------------------------- piles

local function pileGap(count: number): number
	return math.min(PILE_GAP, PILES_WIDE / count)
end

local function pileX(pile: number, count: number): number
	return (pile - (count + 1) / 2) * pileGap(count)
end

-- The outer piles stand a little closer, following the table's edge.
local function pileZ(x: number): number
	return PILE_Z + math.abs(x) * 0.12
end

local function chipSlot(x: number, i: number): CFrame
	local tower, level = (i - 1) % TOWERS, (i - 1) // TOWERS
	return kit.spot(
		x + (tower % 2 - 0.5) * 0.94,
		CHIP_H / 2 + level * CHIP_H + 0.03,
		pileZ(x) + (tower // 2 - 0.5) * 0.94
	) * UPRIGHT
end

local function makePiles()
	local scale = kit.stage().scale
	for i = 1, #state.base do
		local x = pileX(i, #state.base)
		local pad = Instance.new("Part")
		pad.Name = "PilePad"
		pad.Shape = Enum.PartType.Cylinder
		pad.Size = Vector3.new(0.03, 2.3 * scale, 2.3 * scale)
		pad.CFrame = kit.spot(x, 0.015, pileZ(x)) * UPRIGHT
		pad.Material = Enum.Material.SmoothPlastic
		pad.Color = RoomThemes.current().pad
		pad.Anchored = true
		pad.CanCollide = false
		pad.CanQuery = false
		pad.CanTouch = false
		pad.CastShadow = false
		pad.Parent = kit.folder
		piles[i] = {
			x = x,
			chips = {},
			sign = kit.sign(kit.spot(x, 2.1, pileZ(x)).Position, 0.8),
			pad = pad,
			cards = {},
		}
	end
end

-- Lights the pad under the pile I went for; nil puts them all out.
local function markPile(mine: number?)
	for i, pile in piles do
		pile.pad.Color = if i == mine then Theme.Color.Gold else RoomThemes.current().pad
	end
end

-- Makes a pile as big as `points`; with `drop` the new chips fall onto it.
local function setPile(index: number, points: number, drop: boolean)
	local pile = piles[index]
	local want = math.min(math.ceil(points / CHIP_VALUE), CHIPS_MOST)
	while #pile.chips > want do
		(table.remove(pile.chips) :: BasePart):Destroy()
	end
	local first = #pile.chips
	for i = first + 1, want do
		local goal = chipSlot(pile.x, i)
		local chip = kit.newChip(0, if drop then goal + Vector3.new(0, 1.8 + (i - first) * 0.1, 0) else goal)
		pile.chips[i] = chip
		if drop then
			TweenService:Create(
				chip,
				TweenInfo.new(0.25 + (i - first) * 0.02, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = goal }
			):Play()
		end
	end
	if drop then
		task.delay(0.3, Sfx.play, "chipClatter", { at = pile.pad, volume = 0.6 })
	end
	pile.sign.Text = if points > 0 then tostring(points) else ""
end

---------------------------------------------------------------- the cards at the piles

-- Where card `k` of `count` lies under its pile, and how big it is: bigger while there are few.
local function grabSpot(pile: number, k: number, count: number): (CFrame, number)
	local x = piles[pile].x
	local size = math.min(BIGGEST, pileGap(#piles) * 0.97 / math.min(count, PER_ROW))
	local across = math.min(PER_ROW, count - (k - 1) // PER_ROW * PER_ROW)
	local column, line = (k - 1) % PER_ROW, (k - 1) // PER_ROW
	return kit.spot(
		x + (column - (across - 1) / 2) * size,
		0.03,
		pileZ(x) + 1.35 + size * 0.63 + line * size * 1.32
	),
		size
end

local function clearGrabs()
	for _, pile in piles do
		for k, card in pile.cards do
			kit.sweep(card, k * 0.03)
		end
		pile.cards = {}
	end
end

-- In on the piles and the cards in front of them.
local function watchPiles()
	local points = {}
	for i, pile in piles do
		local wide = pileGap(#piles) / 2
		for _, x in { pile.x - wide, pile.x + wide } do
			table.insert(points, kit.spot(x, 0, pileZ(x) - 1).Position)
			table.insert(points, kit.spot(x, 2.4, pileZ(x)).Position)
			local rows = math.ceil(math.max(1, #pile.cards) / PER_ROW)
			local _, size = grabSpot(i, 1, #pile.cards)
			table.insert(points, kit.spot(x, 0, pileZ(x) + 1.4 + rows * size * 1.32).Position)
		end
	end
	-- On a phone the player list reaches a third of the way across.
	kit.setShot(3, function()
		return points
	end, if Viewport.isPhone() then 0.31 else 0)
end

---------------------------------------------------------------- phases

local function render(newPhase: boolean)
	HandsOffHud.render(state, myIndex(), newPhase)
end

local function lightSeats()
	for i, p in state.players do
		kit.light(i, if p.live then Theme.Color.Gold else nil)
	end
end

local function onDeal()
	clearGrabs()
	kit.clearPicks()
	markPile(nil)
	lightSeats()
	local from = GROW_AT
	if state.number == 1 then
		from = OPENING
		kit.openOnDealer(OPENING - 0.5)
	else
		kit.watchTable()
	end
	local yaws = {}
	for i in piles do
		table.insert(yaws, TableKit.dealerYaw(piles[i].pad.Position))
	end
	Dealer.perform("deal", state.at + from - 0.35, { step = GROW_STEP, yaws = yaws })
	for i in piles do
		kit.at(from + (i - 1) * GROW_STEP, function()
			setPile(i, state.piles[i], true)
		end)
	end
	render(true)
end

local function onPick()
	for i in piles do
		setPile(i, state.piles[i], false)
	end
	kit.watchTable()
	render(true)
end

-- One pile goes to whoever is alone on it, or to nobody.
local function settlePile(index: number)
	local pile = piles[index]
	local outcome = state.show.piles[index]
	local alone = #outcome.who == 1
	for _, card in pile.cards do
		TableKit.glow(
			card.part,
			if alone then Theme.Color.GoldSoft else Theme.Color.Danger,
			if alone then 0.8 else 0.6
		)
	end
	if alone then
		local who = outcome.who[1]
		local taken = pile.chips
		pile.chips = {}
		pile.sign.Text = ""
		kit.pay(who, state.players[who].score, outcome.value, taken)
		TableFx.sparkle(pile.pad, 14 + index * 6, Theme.Color.GoldSoft)
		Sfx.play("pluck", { at = pile.pad, speed = 0.94 + index * 0.06 })
		local seat = kit.seat(who)
		if seat and outcome.value >= HandsOff.BIG then
			Dealer.perform("point", now(), { yaw = TableKit.dealerYaw(seat.area.Position) })
		end
	else
		kit.float(pile.pad, "HANDS OFF!", Theme.Color.DangerSoft)
		for _, chip in pile.chips do
			TableFx.hop(chip, 0.8)
		end
		RoomCamera.kick(0.35, 0.35)
		Sfx.play("softThump", { at = pile.pad })
	end
	HandsOffHud.settle(index)
end

local function onShow()
	local outcomes = state.show.piles
	for i, outcome in outcomes do
		setPile(i, outcome.value, false)
	end
	for i, p in state.players do
		if p.live then
			kit.layPick(i, p.id) -- whoever ran out of time had one picked for them
		end
	end
	kit.watchTable()
	render(true)
	kit.at(HandsOff.FLY, function()
		Sfx.play("cardShuffle", { at = kit.stage().frame.Position })
		for index, outcome in outcomes do
			for k, who in outcome.who do
				local seat = kit.seat(who)
				local card = seat and seat.pick
				if seat and card then
					seat.pick = nil
					table.insert(piles[index].cards, card)
					local p = state.players[who]
					TableKit.showFace(card, function(holder, deck)
						PlayingCard.player(holder, p.name, if p.bot then nil else p.id, deck)
					end)
					local goal, size = grabSpot(index, k, #outcome.who)
					kit.move(
						card,
						HandsOff.LANDED - HandsOff.FLY,
						{ to = goal, turn = 0, scale = size, hop = 1.6 }
					)
				end
			end
		end
		watchPiles()
	end)
	local beats, total = HandsOff.beats(outcomes)
	for _, beat in beats do
		kit.at(beat.at, function()
			settlePile(beat.pile)
		end)
	end
	kit.at(total - 1, HandsOffHud.settledAll)
end

local function onOver()
	clearGrabs()
	kit.clearPicks()
	markPile(nil)
	for i in piles do
		setPile(i, 0, false)
	end
	render(true)
	kit.celebrate(state.winner)
end

---------------------------------------------------------------- wiring

local function clear()
	piles = {}
	kit.close()
end

-- Puts everything on the table as it stands before this phase plays.
local function setUp()
	makePiles()
	for i in piles do
		if state.phase == "deal" then
			local times = if state.last then 2 else 1
			setPile(i, state.piles[i] / times - state.base[i], false)
		end
	end
	for i, p in state.players do
		kit.setBank(i, p.score - (if state.phase == "show" then p.got else 0))
	end
end

local PHASES = { deal = onDeal, pick = onPick, show = onShow, over = onOver }

local function onState(new: any)
	if type(new) ~= "table" then
		return
	end
	local before = state
	state = if new.active then new else nil
	if not state then
		if before then
			clear()
			HandsOffHud.render(nil, nil, false)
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
		render(false) -- someone picked, or a seat changed hands
	end
	if state.phase == "pick" then
		for i, p in state.players do
			if p.locked then
				kit.layPick(i, p.id)
			end
		end
	end
end

function HandsOffTable.start(roomMap: Instance)
	kit.start(roomMap)
	HandsOffHud.start(function(pile: number)
		markPile(pile)
		Sfx.play("chipClack", { at = piles[pile].pad })
		NetClient.fire("Grab_Pick", state.turn, pile)
	end)
	NetClient.on("Grab_State", onState)
	RunService.RenderStepped:Connect(function()
		if kit.isOpen() and state then
			kit.step()
			HandsOffHud.step(now() - state.at)
		end
	end)
end

return HandsOffTable
