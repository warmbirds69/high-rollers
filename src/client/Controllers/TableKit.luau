--!strict
-- What the table games that are played with cards and chips have in common in the 3D room:
-- where the table is, the camera over it, cards that glide and turn over, chips that fly, and
-- at every player's place a lamp, the card they picked and the chips they have won.
--
-- A game makes one kit, opens it when a match starts and closes it at the end. Everything it
-- puts on the table goes in the kit's folder, so closing leaves the table as it was.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local CardDecks = require(ReplicatedStorage.Shared.Config.CardDecks)
local RoomThemes = require(ReplicatedStorage.Shared.Config.RoomThemes)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local ChipStacks = require(script.Parent.ChipStacks)
local Dealer = require(script.Parent.DealerController)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableLamps = require(script.Parent.TableLamps)
local TableSpot = require(script.Parent.TableSpot)

local TableKit = {}

local SPOT_RADIUS = 5.9 -- the free space games are laid out for; other tables scale them
local PICK = Vector3.new(0.9, 0.03, 1.26) -- a pick in front of a player
local DRAWN = Vector2.new(130, 182) -- a card face as it is laid out: text stops growing at 100...
local SHARP = 2.4 -- ...so it is laid out small and enlarged this much
local FOV = 44
local PITCH = math.rad(44) -- how steeply the camera looks down on the table
local BANK_VALUE = 75 -- points for each chip in front of a player
local BANK_MOST = 20
local PRIZE_CHIPS = 9
local HANDOVER = 0.2 -- seconds after closing in which another kit may open and carry on

TableKit.CHIP_H = 0.14
TableKit.UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a chip's axis is its X

local CHIP_H, UPRIGHT = TableKit.CHIP_H, TableKit.UPRIGHT

export type Card = {
	part: Part,
	at: CFrame, -- where it lies, face up
	turn: number, -- 0 = face up, pi = face down
	size: Vector3,
	scale: number,
	lift: number,
	deck: CardDecks.Look?, -- of whoever holds it; nil = the room's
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
export type Move = { to: CFrame?, turn: number?, scale: number?, hop: number?, done: (() -> ())? }
export type Seat = { area: BasePart, pick: Card?, chips: { BasePart }, lamp: Part }
export type Stage = { frame: CFrame, scale: number, lamps: TableLamps.Lamps }

local open = 0 -- kits that are open: one, or none

local function now(): number
	return workspace:GetServerTimeNow()
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function bankCount(score: number): number
	return math.min(math.ceil(score / BANK_VALUE), BANK_MOST)
end

-- In front of a player, beside their pick: two columns.
local function bankSlot(area: BasePart, i: number): CFrame
	local column, level = (i - 1) // 10, (i - 1) % 10
	return area.CFrame
		* CFrame.new(0.62, area.Size.Y / 2 + CHIP_H / 2 + level * CHIP_H, 0.28 - column * 0.86)
		* UPRIGHT
end

local function side(part: BasePart, face: Enum.NormalId, draw: (Frame) -> (), sharp: number)
	local gui = Instance.new("SurfaceGui")
	gui.Name = face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	-- On top of a part the canvas runs along its Z, so the card is drawn turned a quarter.
	gui.CanvasSize = Vector2.new(DRAWN.Y, DRAWN.X) * sharp
	gui.LightInfluence = 0.5
	local holder = Instance.new("Frame")
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromOffset(DRAWN.X, DRAWN.Y)
	holder.Rotation = 90
	holder.BorderSizePixel = 0
	local scale = Instance.new("UIScale")
	scale.Scale = sharp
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

-- Which way the dealer has to turn, in degrees, to face `target`.
local function dealerYaw(target: Vector3): number
	local root = Dealer.root()
	if not root then
		return 0
	end
	local rel = root.CFrame:PointToObjectSpace(target)
	return math.clamp(math.deg(math.atan2(-rel.X, -rel.Z)), -70, 70)
end

TableKit.dealerYaw = dealerYaw

-- Puts something on the front of a card, in the deck it belongs to; a card starts with only a
-- back. `sharp`: less than usual lets text grow bigger on it.
function TableKit.showFace(card: Card, draw: (Frame, CardDecks.Look?) -> (), sharp: number?)
	side(card.part, Enum.NormalId.Top, function(holder)
		draw(holder, card.deck)
	end, sharp or SHARP)
end

local function drawBack(card: Card)
	local old = card.part:FindFirstChild(Enum.NormalId.Bottom.Name)
	if old then
		old:Destroy()
	end
	card.part.Color = (card.deck or RoomThemes.current().cards).edge
	side(card.part, Enum.NormalId.Bottom, function(holder)
		PlayingCard.back(holder, card.deck)
	end, SHARP)
end

-- The card is now this player's (a UserId), so it turns into one of their deck. Call it before
-- showFace. Whenever a card changes hands, or its back would tell where it came from.
function TableKit.give(card: Card, userId: number?)
	local deck = CardDecks.of(userId)
	if deck ~= card.deck then
		card.deck = deck
		drawBack(card)
	end
end

TableKit.place = place

function TableKit.glow(part: BasePart, color: Color3, fill: number)
	local light = Instance.new("Highlight")
	light.FillColor = color
	light.FillTransparency = fill
	light.OutlineColor = color
	light.DepthMode = Enum.HighlightDepthMode.Occluded
	light.Parent = part
end

-- Moves a chip in an arc from where it is; `done` when it lands.
function TableKit.throw(chip: BasePart, goal: CFrame, time: number, hop: number, done: (() -> ())?)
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

local throw = TableKit.throw

-- `name`: of the folder in Workspace. `clearArea`: the part of the screen the game's HUD
-- leaves free, as fractions of the height it is given.
function TableKit.new(name: string, clearArea: (number) -> (number, number))
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = workspace

	local map: Instance? = nil
	local stage: Stage? = nil -- the table, while a match is on
	local seats: { [number]: Seat } = {} -- by player index
	local glides: { [Card]: Glide } = {}
	local phaseId = 0 -- counts phases, so what one planned doesn't happen in the next
	local phaseStart = 0

	local kit = { folder = folder }

	function kit.start(roomMap: Instance)
		map = roomMap
	end

	function kit.marker(markerName: string): BasePart?
		local markers = map and (map :: Instance):FindFirstChild("Markers")
		local found = markers and markers:FindFirstChild(markerName)
		return if found and found:IsA("BasePart") then found else nil
	end

	-- The table seen from the camera's side: +X to the right, -Z towards the dealer.
	function kit.stage(): Stage
		return stage :: Stage
	end

	function kit.isOpen(): boolean
		return stage ~= nil
	end

	-- A point on the table, laid out for a table of the usual size.
	function kit.spot(x: number, y: number, z: number): CFrame
		local s = stage :: Stage
		return s.frame * CFrame.new(x * s.scale, y, z * s.scale)
	end

	---------------------------------------------------------------- phases

	-- A new phase began at server time `start`: whatever the last one still planned is dropped.
	function kit.phase(start: number)
		phaseId += 1
		phaseStart = start
	end

	-- Runs `fn` at `seconds` into this phase, or straight away if that has passed.
	function kit.at(seconds: number, fn: () -> ())
		local mine = phaseId
		task.delay(math.max(0, phaseStart + seconds - now()), function()
			if phaseId == mine and stage then
				fn()
			end
		end)
	end

	---------------------------------------------------------------- camera

	-- Fits `points` into the part of the screen the HUD leaves free. Never above the ceiling:
	-- where that is too close for all of them, the lens gets wider.
	local function fit(points: { Vector3 }, left: number): (CFrame, number)
		local s = stage :: Stage
		local camera = workspace.CurrentCamera
		local size = camera.ViewportSize
		local aspect = size.X / math.max(size.Y, 1)
		local top, bottom = clearArea(size.Y)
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
			return math.max((high - low) / 2 / (bottom - top), wide * 1.04 / aspect / (1 - left)),
				(high + low) / 2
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
		local turn = math.atan(half * aspect * left)
		return CFrame.new(focus - look.LookVector * distance)
			* look.Rotation
			* CFrame.Angles(tip, 0, 0)
			* CFrame.Angles(0, turn, 0),
			math.deg(math.atan(half)) * 2
	end

	-- `left`: the part of the screen's width on the left to stay clear of.
	function kit.setShot(ease: number, points: () -> { Vector3 }, left: number?)
		local shot: RoomCamera.Shot
		shot = {
			get = function()
				if not stage then
					return workspace.CurrentCamera.CFrame
				end
				local cf, fov = fit(points(), left or 0)
				shot.fov = fov
				return cf
			end,
			fov = FOV,
			ease = ease,
		}
		RoomCamera.setShot(shot)
	end

	-- Everyone's place, the table and the dealer.
	function kit.watchTable(ease: number?)
		local s = stage :: Stage
		local points = { s.frame * Vector3.new(0, 2.8, -9.6 * s.scale) }
		for _, seat in seats do
			local area = seat.area
			for _, x in { -1, 1 } do
				table.insert(points, area.CFrame * Vector3.new(x * area.Size.X / 2, 0, area.Size.Z / 2))
			end
		end
		s.lamps.show(false)
		kit.setShot(ease or 3.5, function()
			return points
		end)
	end

	-- Opens a match close on the dealer and his hands, then goes up over the table.
	function kit.openOnDealer(seconds: number)
		local root = Dealer.root()
		if not root then
			kit.watchTable()
			return
		end
		local look = root.CFrame.LookVector
		RoomCamera.setShot({
			get = function()
				local target = root.Position + look * 1.4 + Vector3.new(0, 0.7, 0)
				return CFrame.lookAt(root.Position + look * 6.4 + Vector3.new(0, 1.7, 0), target)
			end,
			fov = 46,
			ease = 6,
		})
		kit.at(seconds, kit.watchTable)
	end

	---------------------------------------------------------------- cards

	-- Face down until it is turned; showFace puts something on the other side. `userId`: of the
	-- player it belongs to, if any.
	function kit.newCard(size: Vector3, from: CFrame, userId: number?): Card
		local part = Instance.new("Part")
		part.Name = "TableCard"
		part.Material = Enum.Material.SmoothPlastic
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		local card: Card = {
			part = part,
			at = from,
			turn = math.pi,
			size = size,
			scale = 1,
			lift = 0,
			deck = CardDecks.of(userId),
		}
		drawBack(card)
		place(card)
		part.Parent = folder
		return card
	end

	function kit.move(card: Card, time: number, goal: Move)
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

	-- Every frame.
	function kit.step()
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

	function kit.drop(card: Card)
		glides[card] = nil
		card.part:Destroy()
	end

	-- Off the table to the dealer.
	function kit.sweep(card: Card, delay: number)
		task.delay(delay, function()
			if not (card.part.Parent and stage) then
				return
			end
			kit.move(card, 0.4, {
				to = kit.spot(-2.6, 0.1, -6),
				turn = math.pi,
				scale = card.scale * 0.4,
				hop = 0.5,
				done = function()
					kit.drop(card)
				end,
			})
		end)
	end

	---------------------------------------------------------------- chips

	function kit.newChip(value: number, at: CFrame): BasePart
		local chip = ChipStacks.newPiece(value)
		chip.CanQuery = false
		chip.CFrame = at
		chip.Parent = folder
		return chip
	end

	-- The chips a player has won so far, as they stand.
	function kit.setBank(index: number, score: number)
		local seat = seats[index]
		if not seat then
			return
		end
		local want = bankCount(score)
		while #seat.chips > want do
			(table.remove(seat.chips) :: BasePart):Destroy()
		end
		for i = #seat.chips + 1, want do
			seat.chips[i] = kit.newChip(0, bankSlot(seat.area, i))
		end
	end

	-- Takes chips off a player until they have as many as `score` is worth.
	function kit.takeBack(index: number, score: number): { BasePart }
		local seat = seats[index]
		local out = {}
		while seat and #seat.chips > bankCount(score) do
			table.insert(out, table.remove(seat.chips) :: BasePart)
		end
		return out
	end

	-- Text that floats over a point on the table and stays, such as a pile's total.
	function kit.sign(at: Vector3, height: number): TextLabel
		local base = Instance.new("Part")
		base.Name = "Sign"
		base.Anchored, base.CanCollide, base.CanQuery, base.CanTouch = true, false, false, false
		base.Transparency = 1
		base.Size = Vector3.one * 0.1
		base.Position = at
		base.Parent = folder
		local gui = Instance.new("BillboardGui")
		gui.Adornee = base
		gui.AlwaysOnTop = true
		gui.Size = UDim2.fromScale(height * 4.4, height)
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
		return label
	end

	-- A few words that rise from `part` and fade.
	function kit.float(part: BasePart, text: string, color: Color3)
		local gui = Instance.new("BillboardGui")
		gui.Adornee = part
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

	-- Points fly to a player as the chips `taken` from a pile. `score` is what they have now.
	function kit.pay(index: number, score: number, points: number, taken: { BasePart })
		local seat = seats[index]
		if not seat then
			return
		end
		local area = seat.area
		kit.float(area, `+{points}`, Theme.Color.GoldSoft)
		for k, chip in taken do
			local slot = #seat.chips + 1
			local stays = slot <= bankCount(score)
			if stays then
				seat.chips[slot] = chip
			end
			task.delay((k - 1) * math.min(0.07, 0.8 / #taken), function()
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
		-- A small pile can be worth more of these chips than it had.
		task.delay(0.7, function()
			if stage and seats[index] == seat and #seat.chips < bankCount(score) then
				kit.setBank(index, score)
			end
		end)
	end

	---------------------------------------------------------------- seats

	function kit.seat(index: number): Seat?
		return seats[index]
	end

	-- The lamp at a player's place: `color` lit up, or dark.
	function kit.light(index: number, color: Color3?)
		local seat = seats[index]
		if seat then
			seat.lamp.Material = if color then Enum.Material.Neon else Enum.Material.SmoothPlastic
			seat.lamp.Color = color or RoomThemes.current().pad
		end
	end

	local function makeSeats(players: { { seat: number } })
		for i, p in players do
			local area = kit.marker(`CardArea_{p.seat}`)
			if area then
				local lamp = Instance.new("Part")
				lamp.Name = "SeatLamp"
				lamp.Size = Vector3.new(area.Size.X * 0.95, 0.04, 0.09)
				lamp.CFrame = area.CFrame * CFrame.new(0, area.Size.Y / 2 + 0.02, area.Size.Z / 2 + 0.05)
				lamp.Anchored = true
				lamp.CanCollide = false
				lamp.CanQuery = false
				lamp.CanTouch = false
				lamp.CastShadow = false
				lamp.Parent = folder
				seats[i] = { area = area, pick = nil, chips = {}, lamp = lamp }
			end
		end
	end

	-- Someone (`userId`) has picked: their card slides out, face down.
	function kit.layPick(index: number, userId: number?)
		local s = stage :: Stage
		local seat = seats[index]
		if not seat or seat.pick then
			return
		end
		local area = seat.area
		-- It lies the right way up for the camera, not for the player: everyone reads it at once.
		local spot = area.CFrame * Vector3.new(-0.48, area.Size.Y / 2 + PICK.Y / 2 + 0.01, 0)
		local edge = area.CFrame * Vector3.new(-0.48, 0.5, area.Size.Z / 2 + 1)
		local card = kit.newCard(PICK, CFrame.new(edge) * s.frame.Rotation, userId)
		seat.pick = card
		kit.move(card, 0.3, { to = CFrame.new(spot) * s.frame.Rotation, hop = 0.3 })
		Sfx.play("cardDeal", { at = spot, volume = 0.7 })
	end

	function kit.clearPicks()
		for i, seat in seats do
			if seat.pick then
				kit.sweep(seat.pick, i * 0.02)
				seat.pick = nil
			end
		end
	end

	-- The end of a match: the House Prize comes from the dealer's tray, chip by chip, while he
	-- claps for the winner and the camera goes in on them. `height`: of what the game has lying
	-- there, for the chips to land on.
	function kit.celebrate(winner: number, height: number?)
		kit.watchTable()
		local s = stage :: Stage
		local seat = seats[winner]
		if not seat then
			return
		end
		local area = seat.area
		for i in seats do
			kit.light(i, if i == winner then Theme.Color.Gold else nil)
		end
		Dealer.perform("clap", phaseStart + 0.4, { yaw = dealerYaw(area.Position) })
		kit.at(0.9, function()
			kit.setShot(2.5, function()
				local points = {}
				for _, x in { -3, 3 } do
					for _, z in { -2, 3 } do
						table.insert(points, area.Position + s.frame:VectorToWorldSpace(Vector3.new(x, 0, z)))
						table.insert(
							points,
							area.Position + s.frame:VectorToWorldSpace(Vector3.new(x, 3.4, z))
						)
					end
				end
				return points
			end)
		end)
		local tray = kit.marker("ChipTray")
		local from = if tray
			then tray.Position + Vector3.new(0, 0.4, 0)
			else s.frame * Vector3.new(0, 0.4, -6)
		for i = 1, PRIZE_CHIPS do
			kit.at(1.3 + i * 0.12, function()
				local chip = kit.newChip(1000, CFrame.new(from) * UPRIGHT)
				-- Towards the middle of the table from the winner's own stack.
				local goal = area.CFrame
					* CFrame.new(
						0.9 * ((i - 1) % 3 - 1),
						area.Size.Y / 2 + (height or 0) + CHIP_H / 2 + (i - 1) // 3 * CHIP_H,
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

	---------------------------------------------------------------- opening and closing

	-- Finds the table and lays out a place for everyone (`seat`: their seat number). False
	-- while the map isn't there yet.
	function kit.open(players: { { seat: number } }): boolean
		if stage then
			return true
		end
		local spot = if map then TableSpot.find(map) else nil
		if not (map and spot) then
			return false
		end
		local centre = spot.centre.Position
		local dealer, camera = kit.marker("DealerSpot"), kit.marker("RoomCamera")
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
		open += 1
		ChipStacks.setAway(true) -- the match chips and picks go where they stand
		makeSeats(players)
		return true
	end

	-- The camera, the lamps and everyone's own chips go back to normal, unless the match goes on
	-- in another kit (the Final Card).
	function kit.close()
		phaseId += 1
		table.clear(glides)
		table.clear(seats)
		folder:ClearAllChildren()
		local was = stage
		if was then
			stage = nil
			open -= 1
			task.delay(HANDOVER, function()
				if open == 0 then
					was.lamps.show(true)
					RoomCamera.setShot(nil)
					ChipStacks.setAway(false)
				end
			end)
		end
	end

	return kit
end

return TableKit
