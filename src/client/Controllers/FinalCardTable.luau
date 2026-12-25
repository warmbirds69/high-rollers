--!strict
-- The Final Card in the 3D room: the room goes dark round the table, the dealer lays out a few
-- cards face down, and the picture of whoever grabs one lands under it. Then the cards nobody
-- took are swept away and the others turn over one by one. Takes over the table from whichever
-- game was tied. Draws only what the server sends (Final_State).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local FinalCard = require(ReplicatedStorage.Shared.Games.FinalCard)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local FinalCardHud = require(script.Parent.Parent.UI.Screens.FinalCardHud)
local Viewport = require(script.Parent.Parent.UI.Core.Viewport)
local Dealer = require(script.Parent.DealerController)
local DealerDeck = require(script.Parent.DealerDeck)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableKit = require(script.Parent.TableKit)

local FinalCardTable = {}

local CARD = Vector3.new(1.5, 0.03, 2.1)
local PICTURE = Vector3.new(0.86, 0.03, 1.2) -- of whoever has the card, under it
local BETWEEN = 0.1 -- the two
local DEEP = CARD.Z + BETWEEN + PICTURE.Z
local ONE_ROW = 6 -- the most cards in a single row
local ROOM = 1.65 -- from one card to the next, at normal size
local MIDDLE = -0.4 -- towards the dealer
local GLIDE = 0.4
local NUMBER_SHARP = 1 -- the numbers fill their cards

local kit = TableKit.new("HR_FinalCard", FinalCardHud.clearArea)

local state: any = nil
local cards: { [number]: TableKit.Card } = {}
local pictures: { [number]: TableKit.Card } = {} -- by card
local best: number? = nil -- the highest card turned over so far
local lit: TableKit.Card? = nil -- the card the mouse is on
local deck: DealerDeck.Deck? = nil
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

local function render(newPhase: boolean)
	FinalCardHud.render(state, myIndex(), newPhase)
end

---------------------------------------------------------------- where things lie

-- Card `k` of `count` and the picture under it, and how big they are.
local function slot(k: number, count: number): (CFrame, CFrame, number)
	local rows = if count > ONE_ROW then 2 else 1
	local per = math.ceil(count / rows)
	local gap = if rows == 1 then math.min(1.95, 10 / per) else math.min(1.65, 9 / per)
	local scale = gap / ROOM
	local line = (k - 1) // per
	local across = math.min(per, count - line * per)
	local x = ((k - 1) % per - (across - 1) / 2) * gap
	local z = (if rows == 1 then MIDDLE else 0) + (line - (rows - 1) / 2) * (DEEP + 0.2) * scale
	return kit.spot(x, 0.03, z - (DEEP - CARD.Z) / 2 * scale),
		kit.spot(x, 0.03, z + (DEEP - PICTURE.Z) / 2 * scale),
		scale * kit.stage().scale
end

-- The camera on these cards and their pictures.
local function watch(ease: number, which: { number })
	kit.setShot(ease, function()
		local points = {}
		for _, card in which do
			local c = cards[card]
			if c then
				local x, z = CARD.X * c.scale * 0.7, CARD.Z * c.scale / 2
				for _, side in { -x, x } do
					table.insert(points, c.at * Vector3.new(side, 0, -z * 1.2))
					table.insert(
						points,
						c.at * Vector3.new(side, 0, z + (BETWEEN + PICTURE.Z) * c.scale * 1.1)
					)
				end
			end
		end
		return if #points > 0 then points else { kit.stage().frame.Position }
	end, if Viewport.isPhone() then 0.31 else 0)
end

local function allCards(): { number }
	local list = {}
	for card in cards do
		table.insert(list, card)
	end
	return list
end

local function mark(card: TableKit.Card, color: Color3?, fill: number)
	local old = card.part:FindFirstChildOfClass("Highlight")
	if old then
		old:Destroy()
	end
	if color then
		TableKit.glow(card.part, color, fill)
	end
end

---------------------------------------------------------------- the light

-- The room goes dark but for the table; on this screen only.
local function setDark(dark: boolean)
	if dark and not mood then
		local effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "HR_FinalMood"
		effect.Parent = Lighting
		mood = effect
		local lamp = Instance.new("Part")
		lamp.Name = "FinalLamp"
		lamp.Anchored, lamp.CanCollide, lamp.CanQuery, lamp.CanTouch = true, false, false, false
		lamp.Transparency = 1
		lamp.Size = Vector3.one * 0.1
		lamp.CFrame = kit.spot(0, 9, 0)
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Bottom
		light.Angle = 62
		light.Range = 16
		light.Brightness = 0
		light.Color = Color3.fromRGB(255, 226, 178)
		light.Parent = lamp
		lamp.Parent = kit.folder
		TweenService:Create(light, TweenInfo.new(1), { Brightness = 2.4 }):Play()
	end
	if mood then
		TweenService:Create(mood, TweenInfo.new(0.8), {
			Brightness = if dark then -0.12 else 0,
			Contrast = if dark then 0.25 else 0,
			Saturation = if dark then -0.25 else 0,
		}):Play()
	end
	local lamp = kit.folder:FindFirstChild("FinalLamp")
	if lamp and not dark then
		lamp:Destroy()
	end
end

local function lightSeats(only: number?)
	for i in state.players do
		local on = if only then i == only else table.find(state.final.who, i) ~= nil
		kit.light(i, if on then Theme.Color.Gold else nil)
	end
end

---------------------------------------------------------------- cards

local function newCard(from: CFrame, scale: number): TableKit.Card
	local card = kit.newCard(CARD, from)
	card.scale = scale
	TableKit.place(card)
	return card
end

-- Lays out what is there already, without any show.
local function setCards()
	local count = #state.final.owners
	for card = 1, count do
		if not cards[card] then
			local at, _, scale = slot(card, count)
			cards[card] = newCard(at, scale)
		end
	end
end

-- The picture of everyone who has taken a card flies from their place to under it.
local function setPictures(fly: boolean)
	local owners = state.final.owners
	for card, owner in owners do
		local seat = kit.seat(owner)
		if owner == 0 or pictures[card] or not seat then
			continue
		end
		local _, goal, scale = slot(card, #owners)
		local p = state.players[owner]
		local from = CFrame.new(seat.area.Position + Vector3.new(0, 0.4, 0)) * goal.Rotation
		if cards[card] then
			TableKit.give(cards[card], p.id)
		end
		local picture = kit.newCard(PICTURE, if fly then from else goal, p.id)
		picture.turn = 0
		picture.scale = if fly then scale * 0.6 else scale
		TableKit.showFace(picture, function(holder, look)
			PlayingCard.player(holder, p.name, if p.bot then nil else p.id, look)
		end)
		TableKit.place(picture)
		pictures[card] = picture
		if fly then
			kit.move(picture, GLIDE, { to = goal, scale = scale, hop = 1.2 })
			Sfx.play("cardDeal", { at = seat.area.Position, volume = 1.2 })
			task.delay(GLIDE, function()
				if picture.part.Parent then
					Sfx.play("chipClack", { at = goal.Position })
				end
			end)
			kit.light(owner, nil)
		end
	end
end

local function hover(card: number?)
	if lit and lit.part.Parent then
		mark(lit, nil, 1)
	end
	lit = if card then cards[card] else nil
	if lit then
		mark(lit, Theme.Color.GoldSoft, 0.8)
	end
end

---------------------------------------------------------------- phases

local function onDeal()
	setDark(true)
	lightSeats()
	kit.watchTable()
	render(true)
	Sfx.play("softThump", { volume = 1.4, speed = 0.7 })
	deck = deck or DealerDeck.new(kit.folder)
	local count = #state.final.owners
	local step = FinalCard.DEAL_LAST / count
	local yaws = {}
	for card = 1, count do
		table.insert(yaws, TableKit.dealerYaw((slot(card, count)).Position))
	end
	Dealer.perform("deal", state.at + FinalCard.DEAL_FROM - 0.2, { step = step, yaws = yaws })
	for card = 1, count do
		kit.at(FinalCard.DEAL_FROM + (card - 1) * step, function()
			local goal, _, scale = slot(card, count)
			local hand = if deck then deck:hand() else kit.spot(0, 1.5, -7).Position
			local dealt = newCard(CFrame.new(hand) * goal.Rotation, scale * 0.4)
			cards[card] = dealt
			kit.move(dealt, GLIDE, { to = goal, scale = scale, hop = 0.7 })
			Sfx.play("cardDeal", { at = goal.Position, volume = 0.8 })
		end)
	end
end

local function onGrab()
	setCards()
	lightSeats()
	setPictures(false)
	watch(3, allCards())
	render(true)
end

local function turnOver(card: number, last: boolean)
	local own = cards[card]
	local owner, value = state.final.owners[card], state.final.cards[card]
	local before = if best then cards[best] else nil
	if not best or value > state.final.cards[best] then
		if before then
			mark(before, Theme.Color.Danger, 0.7)
		end
		best = card
		mark(own, Theme.Color.GoldSoft, 0.85)
		lightSeats(owner)
		TableFx.sparkle(own.part, if last then 40 else 12, Theme.Color.GoldSoft)
		Sfx.play("chipClatter", { at = own.part.Position, speed = 0.85 + value * 0.03 })
	else
		mark(own, Theme.Color.Danger, 0.7)
		Sfx.play("softThump", { at = own.part.Position })
	end
	if last and best then
		local winner = cards[best]
		RoomCamera.kick(0.5, 0.4)
		TableFx.shockwave(kit.folder, winner.part.Position, 7)
		TableFx.sparkle(winner.part, 40, Theme.Color.GoldSoft)
		local seat = kit.seat(state.final.owners[best])
		if seat then
			Dealer.perform("point", now(), { yaw = TableKit.dealerYaw(seat.area.Position) })
		end
	end
	FinalCardHud.turn(card, last)
end

local function onFlip()
	local final = state.final
	setCards()
	hover(nil)
	setPictures(true) -- whoever ran out of time had one picked for them
	best = nil
	local kept = {}
	for card, owner in final.owners do
		if owner ~= 0 then
			table.insert(kept, card)
		end
	end
	render(true)
	-- What nobody took goes, and the rest move together.
	kit.at(GLIDE + 0.1, function()
		for card, owner in final.owners do
			if owner == 0 and cards[card] then
				kit.sweep(cards[card], card * 0.03)
				cards[card] = nil
			end
		end
		for k, card in kept do
			local at, under, scale = slot(k, #kept)
			kit.move(cards[card], GLIDE, { to = at, scale = scale })
			if pictures[card] then
				kit.move(pictures[card], GLIDE, { to = under, scale = scale })
			end
		end
		watch(2.6, kept)
	end)
	local beats = FinalCard.beats(#final.order)
	for k, card in final.order do
		local last = k == #final.order
		if last and k > 1 then
			-- In on the one to beat and the one that can.
			kit.at(beats[k - 1] + FinalCard.FLIP + 0.4, function()
				watch(1.8, { best or card, card })
			end)
			for beat = 1, 3 do
				kit.at(beats[k] - 0.38 * beat, function()
					Sfx.play("softThump", { volume = 0.8, speed = 0.8 })
				end)
			end
		end
		kit.at(beats[k], function()
			local own = cards[card]
			TableKit.showFace(own, function(holder, look)
				PlayingCard.number(holder, final.cards[card], look)
			end, NUMBER_SHARP)
			kit.move(own, FinalCard.FLIP, { turn = 0, hop = 0.35 })
			Sfx.play("cardDeal", { at = own.at.Position, volume = 1.3, speed = 0.85 })
		end)
		kit.at(beats[k] + FinalCard.FLIP, function()
			turnOver(card, last)
		end)
	end
end

local function onOver()
	setDark(false)
	for _, set in { cards, pictures } do
		for k, card in set do
			kit.sweep(card, k * 0.03)
		end
	end
	cards, pictures = {}, {}
	render(true)
	kit.celebrate(state.winner)
end

---------------------------------------------------------------- wiring

local function clear()
	if deck then
		deck:destroy()
		deck = nil
	end
	if mood then
		mood:Destroy()
		mood = nil
	end
	cards, pictures = {}, {}
	best, lit = nil, nil
	kit.close()
end

local PHASES = { deal = onDeal, grab = onGrab, flip = onFlip, over = onOver }

local function onState(new: any)
	if type(new) ~= "table" then
		return
	end
	local before = state
	state = if new.active then new else nil
	if not state then
		if before then
			clear()
			FinalCardHud.render(nil, nil, false)
		end
		return
	end
	if not kit.isOpen() then
		if not kit.open(state.players) then
			return
		end
		for i, p in state.players do
			kit.setBank(i, p.score)
		end
		if state.phase ~= "over" then
			setDark(true)
		end
		before = nil
	end
	if not before or before.at ~= state.at then
		kit.phase(state.at)
		PHASES[state.phase]()
	else
		render(false) -- someone took a card, or a seat changed hands
		if state.phase == "grab" then
			if
				lit
				and table.find(cards, lit)
				and state.final.owners[table.find(cards, lit) :: number] ~= 0
			then
				hover(nil)
			end
			setPictures(true)
		end
	end
end

-- Where a card is on the screen: its middle and its size.
local function area(card: number): (Vector2, Vector2)
	local own = cards[card]
	if not own then
		return Vector2.zero, Vector2.zero
	end
	local x, z = CARD.X * own.scale / 2, CARD.Z * own.scale / 2
	local low, high = Vector2.one * math.huge, Vector2.one * -math.huge
	for _, corner in
		{ Vector3.new(-x, 0, -z), Vector3.new(x, 0, -z), Vector3.new(-x, 0, z), Vector3.new(x, 0, z) }
	do
		local point = workspace.CurrentCamera:WorldToScreenPoint(own.at * corner)
		low = low:Min(Vector2.new(point.X, point.Y))
		high = high:Max(Vector2.new(point.X, point.Y))
	end
	return (low + high) / 2, high - low
end

function FinalCardTable.start(roomMap: Instance)
	kit.start(roomMap)
	FinalCardHud.start({
		grab = function(card: number)
			NetClient.fire("Final_Grab", state.turn, card)
		end,
		hover = hover,
		area = area,
	})
	NetClient.on("Final_State", onState)
	RunService.RenderStepped:Connect(function()
		if kit.isOpen() and state then
			kit.step()
			FinalCardHud.step(now() - state.at)
		end
	end)
end

return FinalCardTable
