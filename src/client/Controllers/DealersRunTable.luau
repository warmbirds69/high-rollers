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
local ChipStacks = require(script.Parent.ChipStacks)
local Dealer = require(script.Parent.DealerController)
local DealerDeck = require(script.Parent.DealerDeck)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableLamps = require(script.Parent.TableLamps)
local TableSpot = require(script.Parent.TableSpot)

local DealersRunTable = {}

local SPOT_RADIUS = 5.9 -- the free space the sizes below are made for; other tables scale them
local CARD = Vector3.new(1.5, 0.03, 2.1) -- a card in the middle
local DEALT = 1 / 3 -- how big a card still is in the dealer's hand
local PICK = Vector3.new(0.9, 0.03, 1.26) -- a pick in front of a player
local DRAWN = Vector2.new(130, 182) -- a card face as it is laid out: text stops growing at 100...
local SHARP = 2.4 -- ...so it is laid out small and enlarged this much
local PER_ROW = 6
local FOV = 44
local PITCH = math.rad(44) -- how steeply the camera looks down on the table
local HEAP_TOWERS = 5
local HEAP_VALUE = 40 -- points for each chip in the pile
local HEAP_MOST = 45
local BANK_VALUE = 75 -- points for each chip in front of a player
local BANK_MOST = 20
local CHIP_H = 0.14
local PRIZE_CHIPS = 9
local DEAL_STEP = 0.5
local DEAL_RELEASE = 0.35 -- the card leaves the dealer's hand

local STAY = Theme.Color.Purple
local LEAVE = Theme.Color.GoldPressed

type Card = {
	part: Part,
	at: CFrame, -- where it lies, face up
	turn: number, -- 0 = face up, pi = face down
	size: Vector3,
	scale: number,
	lift: number,
}
type Glide = {
	from: CFrame,
	to: CFrame,
	turnFrom: number,
	turnTo: number,
	scaleFrom: number,
	scaleTo: number,
	start: number,
	time: number,
	hop: number,
	done: (() -> ())?,
}
type Seat = { pick: Card?, chips: { BasePart }, lamp: Part }

local map: Instance
local folder: Folder
local state: any = nil
local stage: { frame: CFrame, scale: number, lamps: TableLamps.Lamps }? = nil -- the table, once found
local deck: DealerDeck.Deck? = nil
local row: { Card } = {}
local heap: { BasePart } = {}
local heapLabel: TextLabel? = nil
local seats: { [number]: Seat } = {} -- by player index
local glides: { [Card]: Glide } = {}
local phaseId = 0 -- counts phases, so what one planned doesn't happen in the next

local function now(): number
	return workspace:GetServerTimeNow()
end

local function marker(name: string): BasePart?
	local markers = map:FindFirstChild("Markers")
	local found = markers and markers:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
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

-- Runs `fn` at `seconds` into this phase, or straight away if that has passed.
local function at(seconds: number, fn: () -> ())
	local mine = phaseId
	task.delay(math.max(0, state.at + seconds - now()), function()
		if phaseId == mine and stage then
			fn()
		end
	end)
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

---------------------------------------------------------------- the table

-- The table seen from the camera's side: +X to the right, -Z towards the dealer.
local function findStage(): boolean
	if stage then
		return true
	end
	local spot = TableSpot.find(map)
	if not spot then
		return false
	end
	local centre = spot.centre.Position
	local dealer, camera = marker("DealerSpot"), marker("RoomCamera")
	local away = if dealer
		then dealer.Position - centre
		elseif camera then centre - camera.Position
		else Vector3.zAxis
	away *= Vector3.new(1, 0, 1)
	away = if away.Magnitude > 0.1 then away.Unit else Vector3.zAxis
	stage = {
		frame = CFrame.lookAt(centre, centre + away),
		scale = spot.radius / SPOT_RADIUS,
		lamps = TableLamps.find(map, centre, spot.radius + 1),
	}
	return true
end

---------------------------------------------------------------- camera

-- Fits `points` into the part of the screen the HUD leaves free. Never above the ceiling:
-- where that is too close for all of them, the lens gets wider.
local function fit(points: { Vector3 }): (CFrame, number)
	local s = stage :: any
	local camera = workspace.CurrentCamera
	local size = camera.ViewportSize
	local aspect = size.X / math.max(size.Y, 1)
	local top, bottom = RunHud.clearArea(size.Y)
	local focus = s.frame.Position
	local look = s.frame * CFrame.Angles(-PITCH, 0, 0)
	local function measure(distance: number): (number, number)
		local wide, low, high = 0, math.huge, -math.huge
		for _, point in points do
			local p = look:PointToObjectSpace(point)
			local depth = math.max(distance - p.Z, 0.5)
			wide = math.max(wide, math.abs(p.X) / depth)
			low, high = math.min(low, p.Y / depth), math.max(high, p.Y / depth)
		end
		return math.max((high - low) / 2 / (bottom - top), wide * 1.04 / aspect), (high + low) / 2
	end
	local normal = math.tan(math.rad(FOV / 2))
	local distance = 16
	for _ = 1, 8 do
		distance *= (measure(distance)) / normal
	end
	distance = math.min(distance, (s.lamps.ceiling - focus.Y) / math.sin(PITCH))
	local half, middle = measure(distance)
	-- Tip the camera so the points sit in the middle of the clear area, not of the screen.
	local tip = math.atan(middle) - math.atan(half * (1 - top - bottom))
	return CFrame.new(focus - look.LookVector * distance) * look.Rotation * CFrame.Angles(tip, 0, 0),
		math.deg(math.atan(half)) * 2
end

local function setShot(ease: number, points: () -> { Vector3 })
	local shot: RoomCamera.Shot
	shot = {
		get = function()
			if not stage then
				return workspace.CurrentCamera.CFrame
			end
			local cf, fov = fit(points())
			shot.fov = fov
			return cf
		end,
		fov = FOV,
		ease = ease,
	}
	RoomCamera.setShot(shot)
end

-- Everyone's place, the cards and the dealer.
local function watchTable(ease: number?)
	local s = stage :: any
	local points = { s.frame * Vector3.new(0, 2.8, -9.6 * s.scale) }
	for _, p in state.players do
		local area = marker(`CardArea_{p.seat}`)
		if area then
			for _, x in { -1, 1 } do
				table.insert(points, area.CFrame * Vector3.new(x * area.Size.X / 2, 0, area.Size.Z / 2))
			end
		end
	end
	s.lamps.show(false)
	setShot(ease or 3.5, function()
		return points
	end)
end

-- In on the cards.
local function watchCards()
	setShot(2.6, function()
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

---------------------------------------------------------------- cards

local function side(part: BasePart, face: Enum.NormalId, draw: (Frame) -> ())
	local gui = Instance.new("SurfaceGui")
	gui.Name = face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	-- On top of a part the canvas runs along its Z, so the card is drawn turned a quarter.
	gui.CanvasSize = Vector2.new(DRAWN.Y, DRAWN.X) * SHARP
	gui.LightInfluence = 0.5
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(DRAWN.X, DRAWN.Y)
	holder.Rotation = 90
	holder.BorderSizePixel = 0
	local scale = Instance.new("UIScale")
	scale.Scale = SHARP
	scale.Parent = holder
	holder.Parent = gui
	draw(holder)
	gui.Parent = part
end

local function place(card: Card)
	local size = card.size * card.scale
	card.part.Size = Vector3.new(size.X, card.size.Y, size.Z)
	-- Turning over its long side, it has to come off the felt.
	local up = card.lift + math.abs(math.sin(card.turn)) * size.X / 2
	card.part.CFrame = card.at * CFrame.new(0, up, 0) * CFrame.Angles(0, 0, card.turn)
end

-- Face down until it is turned; `showFace` puts something on the other side.
local function newCard(size: Vector3, from: CFrame): Card
	local part = Instance.new("Part")
	part.Name = "RunCard"
	part.Color = Color3.fromRGB(24, 22, 29)
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	side(part, Enum.NormalId.Bottom, PlayingCard.back)
	local card: Card = { part = part, at = from, turn = math.pi, size = size, scale = 1, lift = 0 }
	place(card)
	part.Parent = folder
	return card
end

local function showFace(card: Card, draw: (Frame) -> ())
	side(card.part, Enum.NormalId.Top, draw)
end

type Move = { to: CFrame?, turn: number?, scale: number?, hop: number?, done: (() -> ())? }
local function move(card: Card, time: number, goal: Move)
	glides[card] = {
		from = card.at,
		to = goal.to or card.at,
		turnFrom = card.turn,
		turnTo = goal.turn or card.turn,
		scaleFrom = card.scale,
		scaleTo = goal.scale or card.scale,
		start = os.clock(),
		time = time,
		hop = goal.hop or 0,
		done = goal.done,
	}
end

local function stepCards()
	for card, g in glides do
		local f = math.clamp((os.clock() - g.start) / g.time, 0, 1)
		local e = smooth(f)
		card.at = g.from:Lerp(g.to, e)
		card.turn = g.turnFrom + (g.turnTo - g.turnFrom) * e
		card.scale = g.scaleFrom + (g.scaleTo - g.scaleFrom) * e
		card.lift = math.sin(e * math.pi) * g.hop
		place(card)
		if f >= 1 then
			glides[card] = nil
			if g.done then
				g.done()
			end
		end
	end
end

local function drop(card: Card)
	glides[card] = nil
	card.part:Destroy()
end

-- Off the table to the dealer.
local function sweep(card: Card, delay: number)
	local s = stage :: any
	task.delay(delay, function()
		if not card.part.Parent then
			return
		end
		move(card, 0.4, {
			to = s.frame * CFrame.new(-2.6 * s.scale, 0.1, -6 * s.scale),
			turn = math.pi,
			scale = card.scale * 0.4,
			hop = 0.5,
			done = function()
				drop(card)
			end,
		})
	end)
end

-- How big the cards are drawn with `count` of them out: bigger while there are few.
local function rowScale(count: number): number
	return math.clamp(6.2 / count, 1, 1.6)
end

-- Where card `i` of `count` lies: rows of six, seven only when all twelve numbers are out.
local function rowSlot(i: number, count: number): CFrame
	local s = stage :: any
	local per = if count > PER_ROW * 2 then PER_ROW + 1 else PER_ROW
	local line, rows = (i - 1) // per, math.ceil(count / per)
	local across = math.min(per, count - line * per)
	local gap = CARD.X * rowScale(count) * (if per > PER_ROW then 1.04 else 1.1)
	local x = ((i - 1) % per - (across - 1) / 2) * gap
	local z = if rows == 1 then 0.4 else -1.05 + line * CARD.Z * 1.08
	return s.frame * CFrame.new(x * s.scale, CARD.Y / 2 + 0.01, z * s.scale)
end

local function newRowCard(value: number, from: CFrame): Card
	local s = stage :: any
	local card = newCard(CARD * Vector3.new(s.scale, 1, s.scale), from)
	showFace(card, function(holder)
		PlayingCard.number(holder, value)
	end)
	return card
end

local function glow(card: Card, color: Color3, fill: number)
	local light = Instance.new("Highlight")
	light.FillColor = color
	light.FillTransparency = fill
	light.OutlineColor = color
	light.DepthMode = Enum.HighlightDepthMode.Occluded
	light.Parent = card.part
end

---------------------------------------------------------------- chips

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a chip's axis is its X

-- Moves a chip in an arc from where it is; `done` when it lands.
local function throw(chip: BasePart, goal: CFrame, time: number, hop: number, done: (() -> ())?)
	local from = chip.CFrame
	local value = Instance.new("NumberValue")
	value.Changed:Connect(function(f)
		chip.CFrame = from:Lerp(goal, f) + Vector3.new(0, math.sin(f * math.pi) * hop, 0)
	end)
	local tween = TweenService:Create(value, TweenInfo.new(time, Enum.EasingStyle.Sine), { Value = 1 })
	tween.Completed:Once(function()
		value:Destroy()
		if chip.Parent and done then
			done()
		end
	end)
	tween:Play()
end

-- Chip `i` of the pile behind the cards: a row of towers, the middle one first.
local function heapSlot(i: number): CFrame
	local s = stage :: any
	local k = (i - 1) % HEAP_TOWERS
	local x = math.ceil(k / 2) * (if k % 2 == 0 then 1 else -1) * 0.92
	local level = (i - 1) // HEAP_TOWERS
	return s.frame
		* CFrame.new(x * s.scale, CHIP_H / 2 + level * CHIP_H, (-3.75 + math.abs(x) * 0.22) * s.scale)
		* UPRIGHT
end

local function newChip(value: number, at_: CFrame): BasePart
	local chip = ChipStacks.newPiece(value)
	chip.CanQuery = false
	chip.CFrame = at_
	chip.Parent = folder
	return chip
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
		local chip = newChip(0, if animate then goal + Vector3.new(0, 1.6 + (i - first) * 0.12, 0) else goal)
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

-- In front of a player, beside their pick: two columns.
local function bankSlot(area: BasePart, i: number): CFrame
	local column, level = (i - 1) // 10, (i - 1) % 10
	return area.CFrame
		* CFrame.new(0.62, area.Size.Y / 2 + CHIP_H / 2 + level * CHIP_H, 0.28 - column * 0.86)
		* UPRIGHT
end

local function bankCount(score: number): number
	return math.min(math.ceil(score / BANK_VALUE), BANK_MOST)
end

local function setBank(index: number, score: number)
	local seat = seats[index]
	local area = marker(`CardArea_{state.players[index].seat}`)
	if not (seat and area) then
		return
	end
	local want = bankCount(score)
	while #seat.chips > want do
		(table.remove(seat.chips) :: BasePart):Destroy()
	end
	for i = #seat.chips + 1, want do
		seat.chips[i] = newChip(0, bankSlot(area, i))
	end
end

-- A number that rises from a player's place and fades.
local function float(area: BasePart, text: string, color: Color3)
	local gui = Instance.new("BillboardGui")
	gui.Adornee = area
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromScale(4, 1)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1.2, 0)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.FontFace = Theme.Font.Title
	label.TextColor3 = color
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Theme.Color.Outline
	label.Parent = gui
	gui.Parent = folder
	TweenService:Create(
		gui,
		TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ StudsOffsetWorldSpace = Vector3.new(0, 3, 0) }
	):Play()
	TweenService:Create(
		label,
		TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 1.3),
		{ TextTransparency = 1, TextStrokeTransparency = 1 }
	):Play()
	task.delay(1.9, function()
		gui:Destroy()
	end)
end

-- A leaver's share flies from the pile to their place.
local function pay(index: number, score: number, each: number, taken: { BasePart })
	local seat = seats[index]
	local area = marker(`CardArea_{state.players[index].seat}`)
	if not (seat and area) then
		return
	end
	float(area, `+{each}`, Theme.Color.GoldSoft)
	for k, chip in taken do
		local slot = #seat.chips + 1
		local stays = slot <= bankCount(score)
		if stays then
			seat.chips[slot] = chip
		end
		task.delay((k - 1) * 0.07, function()
			if not chip.Parent then
				return
			end
			throw(chip, bankSlot(area, slot), 0.55, 1.8, function()
				Sfx.play("chipTick", { at = area })
				if not stays then
					chip:Destroy()
				end
			end)
		end)
	end
end

---------------------------------------------------------------- seats

-- The lamp at a player's place: gold while they are in the run, dark once they are out.
local function lightSeat(index: number, mode: "in" | "out" | "caught")
	local seat = seats[index]
	if not seat then
		return
	end
	local lamp = seat.lamp
	lamp.Material = if mode == "out" then Enum.Material.SmoothPlastic else Enum.Material.Neon
	lamp.Color = if mode == "in"
		then Theme.Color.Gold
		elseif mode == "caught" then Theme.Color.Danger
		else Theme.Color.PurpleDeep
end

local function lightSeats()
	for i, p in state.players do
		lightSeat(i, if p.live then "in" elseif p.caught then "caught" else "out")
	end
end

local function makeSeats()
	for i, p in state.players do
		local area = marker(`CardArea_{p.seat}`)
		if area and not seats[i] then
			local lamp = Instance.new("Part")
			lamp.Name = "RunLamp"
			lamp.Size = Vector3.new(area.Size.X * 0.95, 0.04, 0.09)
			lamp.CFrame = area.CFrame * CFrame.new(0, area.Size.Y / 2 + 0.02, area.Size.Z / 2 + 0.05)
			lamp.Anchored = true
			lamp.CanCollide = false
			lamp.CanQuery = false
			lamp.CanTouch = false
			lamp.CastShadow = false
			lamp.Parent = folder
			seats[i] = { pick = nil, chips = {}, lamp = lamp }
		end
	end
end

-- Someone has picked: their card slides out, face down.
local function layPick(index: number)
	local s = stage :: any
	local seat = seats[index]
	local area = marker(`CardArea_{state.players[index].seat}`)
	if not (seat and area) or seat.pick then
		return
	end
	-- It lies the right way up for the camera, not for the player: everyone reads it at once.
	local spot = area.CFrame * Vector3.new(-0.48, area.Size.Y / 2 + PICK.Y / 2 + 0.01, 0)
	local edge = area.CFrame * Vector3.new(-0.48, 0.5, area.Size.Z / 2 + 1)
	local card = newCard(PICK, CFrame.new(edge) * s.frame.Rotation)
	seat.pick = card
	move(card, 0.3, { to = CFrame.new(spot) * s.frame.Rotation, hop = 0.3 })
	Sfx.play("cardDeal", { at = spot, volume = 0.7 })
end

local function clearPicks()
	for i, seat in seats do
		if seat.pick then
			sweep(seat.pick, i * 0.02)
			seat.pick = nil
		end
	end
end

---------------------------------------------------------------- phases

local function render(revealed: boolean)
	RunHud.render(state, myIndex(), revealed)
end

local function dealerYaw(target: Vector3): number
	local root = Dealer.root()
	if not root then
		return 0
	end
	local rel = root.CFrame:PointToObjectSpace(target)
	return math.clamp(math.deg(math.atan2(-rel.X, -rel.Z)), -70, 70)
end

local function onShuffle()
	for i, card in row do
		sweep(card, i * 0.03)
	end
	row = {}
	clearPicks()
	setHeap(0, false)
	lightSeats()
	deck = deck or DealerDeck.new(folder)
	if deck then
		deck:shuffle(state.at)
	end
	local root = Dealer.root()
	if state.number == 1 and root then
		-- The match opens on the dealer and his hands.
		local look = root.CFrame.LookVector
		RoomCamera.setShot({
			get = function()
				local target = root.Position + look * 1.4 + Vector3.new(0, 0.7, 0)
				return CFrame.lookAt(root.Position + look * 6.4 + Vector3.new(0, 1.7, 0), target)
			end,
			fov = 46,
			ease = 6,
		})
		at(2.5, watchTable)
	else
		watchTable()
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
	local s = stage :: any
	makeRoom(slot)
	local goal = rowSlot(slot, slot)
	Dealer.perform("deal", state.at, { step = DEAL_STEP, yaws = { dealerYaw(goal.Position) } })
	local card = newRowCard(value, goal)
	card.part.Parent = nil -- until it leaves his hand
	at(DEAL_RELEASE, function()
		local from = if deck then deck:hand() else (s.frame * Vector3.new(0, 1.5, -7))
		card.at = CFrame.new(from) * goal.Rotation
		card.scale = DEALT
		place(card)
		card.part.Parent = folder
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
	glow(row[flip.hit], Theme.Color.Danger, 0.55)
	glow(card, Theme.Color.Danger, 0.55)
	RoomCamera.kick(0.7, 0.5)
	TableFx.sound("collide.wav", 0.6, 0.6)
	TableFx.sound("bass.wav", 0.5, 0.7)
	TableFx.sparkle(card.part, 30, Theme.Color.Danger)
	lightSeats()
	-- The pile goes back to the house.
	local s = stage :: any
	labelHeap(0)
	for i, chip in heap do
		task.delay(0.5 + i * 0.012, function()
			if chip.Parent then
				throw(chip, s.frame * CFrame.new(0, 0.2, -7 * s.scale) * UPRIGHT, 0.5, 0.6, function()
					chip:Destroy()
				end)
			end
		end)
	end
	if #heap > 0 then
		task.delay(0.6, Sfx.play, "chipClatter", { at = heapSlot(1).Position })
	end
	heap = {}
	watchTable(5)
end

local function onFlip()
	local flip = state.flip
	local from, turned = DealersRun.turnTimes(flip.risk)
	local tension = DealersRun.tension(flip.risk)
	clearPicks()
	setHeap(flip.before, false)
	local card = dealCard(flip.card, #state.out, from, turned)
	row[#state.out] = card
	if tension > 0.25 then
		at(DealersRun.LAND * 0.5, watchCards)
		for beat = 0, math.floor((from - 0.3) / 0.42) do
			at(0.3 + beat * 0.42, function()
				TableFx.sound("bass.wav", 0.2 + tension * 0.25, 0.65)
			end)
		end
	else
		watchTable()
	end
	render(false)
	at(turned, function()
		if flip.hit then
			caught(card)
		else
			TableFx.sparkle(card.part, 8 + #state.out * 3, Theme.Color.GoldSoft)
			TableFx.sound("electronicpingshort.wav", 0.3, 0.9 + #state.out * 0.09)
			setHeap(state.pile, true)
			task.delay(0.35, function()
				if stage and state and state.phase == "flip" then
					watchTable()
				end
			end)
		end
		render(true)
	end)
end

local function onShow()
	local show = state.show
	for _, pick in show.picks do
		layPick(pick.index) -- whoever ran out of time stays
	end
	render(false)
	at(0.35, function()
		for _, pick in show.picks do
			local card = seats[pick.index] and seats[pick.index].pick
			if card then
				showFace(card, function(holder)
					PlayingCard.word(
						holder,
						if pick.leave then "LEAVE" else "STAY",
						if pick.leave then LEAVE else STAY
					)
				end)
				move(card, 0.35, { turn = 0, scale = 1.15, hop = 0.35 })
			end
		end
		Sfx.play("cardShuffle", { at = (stage :: any).frame.Position })
	end)
	at(0.8, function()
		render(true)
		lightSeats()
		local leavers = #show.left
		if leavers == 0 then
			TableFx.sound("bass.wav", 0.35, 0.8)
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
			local seat = seats[index]
			if seat and seat.pick then
				glow(seat.pick, Theme.Color.GoldSoft, 0.8)
			end
			if show.each > 0 then
				pay(index, state.players[index].score, show.each, shares[n])
			end
		end
		task.delay(0.7, function()
			if stage and state then
				for i, p in state.players do
					if #seats[i].chips < bankCount(p.score) then
						setBank(i, p.score)
					end
				end
			end
		end)
		if leavers == 1 and show.each > 0 then
			local area = marker(`CardArea_{state.players[show.left[1]].seat}`)
			if area then
				TableFx.sparkle(area, 40, Theme.Color.GoldSoft)
				TableFx.sound("electronicpingshort.wav", 0.4, 1.5)
				Dealer.perform("point", now(), { yaw = dealerYaw(area.Position) })
			end
		end
	end)
end

-- Everyone got out: turn the card they got away from.
local function onSafe()
	local show = state.show
	clearPicks()
	setHeap(0, false)
	local turned = DealersRun.LAND + 0.3
	local card = dealCard(show.next, #row + 1, DealersRun.LAND, turned)
	table.insert(row, card)
	render(false)
	at(turned, function()
		glow(card, if show.repeats then Theme.Color.Danger else Theme.Color.PurpleSoft, 0.7)
		if show.repeats then
			glow(row[table.find(state.out, show.next) :: number], Theme.Color.Danger, 0.7)
		end
		render(true)
	end)
end

-- The House Prize comes from the dealer's tray, chip by chip, while he claps.
local function onOver()
	for i, card in row do
		sweep(card, i * 0.03)
	end
	row = {}
	clearPicks()
	setHeap(0, false)
	render(true)
	watchTable()
	local s = stage :: any
	local entry = state.players[state.winner]
	local area = marker(`CardArea_{entry.seat}`)
	if not area then
		return
	end
	for i in state.players do
		lightSeat(i, if i == state.winner then "in" else "out")
	end
	Dealer.perform("clap", state.at + 0.4, { yaw = dealerYaw(area.Position) })
	at(0.9, function()
		setShot(2.5, function()
			local points = {}
			for _, x in { -3, 3 } do
				for _, z in { -2, 3 } do
					table.insert(points, area.Position + s.frame:VectorToWorldSpace(Vector3.new(x, 0, z)))
					table.insert(points, area.Position + s.frame:VectorToWorldSpace(Vector3.new(x, 3.4, z)))
				end
			end
			return points
		end)
	end)
	local tray = marker("ChipTray")
	local from = if tray then tray.Position + Vector3.new(0, 0.4, 0) else s.frame * Vector3.new(0, 0.4, -6)
	for i = 1, PRIZE_CHIPS do
		at(1.3 + i * 0.12, function()
			local chip = newChip(1000, CFrame.new(from) * UPRIGHT)
			-- Towards the middle of the table from the winner's own stack.
			local goal = area.CFrame
				* CFrame.new(
					0.9 * ((i - 1) % 3 - 1),
					area.Size.Y / 2 + CHIP_H / 2 + (i - 1) // 3 * CHIP_H,
					-area.Size.Z / 2 - 0.85
				)
				* UPRIGHT
			throw(chip, goal, 0.7, 2.6, function()
				Sfx.play("chipTick", { at = chip, volume = 1.4, speed = 0.9 + i * 0.04 })
				TableFx.sparkle(chip, 8, Theme.Color.GoldSoft)
			end)
		end)
	end
end

---------------------------------------------------------------- wiring

local function clear()
	phaseId += 1
	if deck then
		deck:destroy()
		deck = nil
	end
	for card in glides do
		glides[card] = nil
	end
	row, heap, seats = {}, {}, {}
	heapLabel = nil
	folder:ClearAllChildren()
	if stage then
		stage.lamps.show(true)
		stage = nil
		RoomCamera.setShot(nil)
		ChipStacks.setAway(false)
	end
end

-- The pile's total, floating over it.
local function makeHeapLabel()
	local s = stage :: any
	local base = Instance.new("Part")
	base.Name = "HeapLabel"
	base.Anchored, base.CanCollide, base.CanQuery, base.CanTouch = true, false, false, false
	base.Transparency = 1
	base.Size = Vector3.one * 0.1
	base.CFrame = s.frame * CFrame.new(0, 1.75, -3.75 * s.scale)
	base.Parent = folder
	local gui = Instance.new("BillboardGui")
	gui.Adornee = base
	gui.AlwaysOnTop = true
	gui.Size = UDim2.fromScale(5, 1.15)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = ""
	label.TextScaled = true
	label.FontFace = Theme.Font.Title
	label.TextColor3 = Theme.Color.GoldSoft
	label.TextStrokeTransparency = 0
	label.TextStrokeColor3 = Theme.Color.Outline
	label.Parent = gui
	gui.Parent = base
	heapLabel = label
end

-- Puts everything on the table as it stands before this phase plays.
local function setUp()
	ChipStacks.setAway(true) -- the match chips and picks go where they stand
	makeHeapLabel()
	makeSeats()
	lightSeats()
	local shown = #state.out
	if state.phase == "flip" then
		shown -= 1 -- the newest one is still to be dealt
	end
	for i = 1, if state.phase == "shuffle" then 0 else shown do
		local card = newRowCard(state.out[i], rowSlot(i, shown))
		card.turn, card.scale = 0, rowScale(shown)
		place(card)
		row[i] = card
	end
	if state.phase == "pick" then
		setHeap(state.pile, false)
	elseif state.phase == "show" then
		setHeap(state.show.before, false)
	end
	for i, p in state.players do
		setBank(i, p.score)
	end
	watchTable()
end

local PHASES = {
	shuffle = onShuffle,
	flip = onFlip,
	show = onShow,
	safe = onSafe,
	over = onOver,
	pick = function()
		watchTable()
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
	if not findStage() then
		return
	end
	if not before then
		setUp()
	end
	if not before or before.at ~= state.at then
		phaseId += 1
		PHASES[state.phase]()
	else
		-- The same phase: someone picked, or a seat changed hands.
		RunHud.render(state, myIndex(), nil)
	end
	if state.phase == "pick" then
		for i, p in state.players do
			if p.locked then
				layPick(i)
			end
		end
	end
end

function DealersRunTable.start(roomMap: Instance)
	map = roomMap
	folder = Instance.new("Folder")
	folder.Name = "HR_DealersRun"
	folder.Parent = workspace
	RunHud.start(function(leave: boolean)
		NetClient.fire("Run_Pick", state.turn, leave)
	end)
	NetClient.on("Run_State", onState)
	RunService.RenderStepped:Connect(function()
		if stage and state then
			stepCards()
			RunHud.step(now() - state.at)
		end
	end)
end

return DealersRunTable
