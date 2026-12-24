--!nonstrict
-- Called Bluff in the 3D room: for every player in the match, face-down cards and a
-- stack of life chips at their seat's card area, a robot badge floating over the
-- seats played by AI (no avatar, ayds), a gold claim bubble over whoever made the
-- last claim, and a cards-up reveal after a call. Also the left-rail button that
-- starts a match. Draws only what the server sends (Bluff_State / Bluff_Reveal /
-- Bluff_Prize).
--
-- Match chips are black and gold and sit beside the card area; your own Table Chips
-- (purple crown towers) stay where they are, so nobody mixes them up. Each match chip
-- on the felt is one stack of CHIP_VALUE. Hover or click a stack to see how many.
-- The House Prize is a glowing pile in the middle of the table: it slides in from the
-- dealer's tray when the match starts and slides to the winner when it ends.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.UI.Core.Create)
local Style = require(script.Parent.Parent.UI.Core.Style)
local Toast = require(script.Parent.Parent.UI.Components.Toast)
local BluffHud = require(script.Parent.Parent.UI.Screens.BluffHud)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local BluffBoard = require(script.Parent.Parent.UI.Screens.BluffBoard)
local CalledBluff = require(ReplicatedStorage.Shared.Games.CalledBluff)
local ChipStacks = require(script.Parent.ChipStacks)
local RoomCamera = require(script.Parent.RoomCamera)

local CalledBluffTable = {}

local CARD = Vector3.new(0.5, 0.02, 0.7) -- a real card's 5:7
local CARD_PX = 200 -- SurfaceGui pixels per stud for the card art
local LIFE_VALUE = 0 -- black and gold match chips

local map: Model
local tableSeats: { BasePart }
local folder: Folder
local seats: { [number]: Model } = {} -- seat index -> drawn model
local revealing = false

local function marker(name: string): BasePart?
	local markers = map:FindFirstChild("Markers")
	local found = markers and markers:FindFirstChild(name)
	return if found and found:IsA("BasePart") then found else nil
end

local function part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	return p
end

local function badge(
	parent: Instance,
	adornee: BasePart,
	text: string,
	offset: number,
	name: string,
	gold: boolean
)
	return Create("BillboardGui", {
		Name = name,
		Adornee = adornee,
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(120, 30),
		StudsOffsetWorldSpace = Vector3.new(0, offset, 0),
		MaxDistance = 140,
		Parent = parent,
		Children = {
			Create("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(30, 30),
				BackgroundColor3 = if gold then Theme.Color.Gold else Theme.Color.Base,
				BackgroundTransparency = 0.1,
				Text = text,
				TextSize = 16,
				TextColor3 = if gold then Theme.Color.TextOnGold else Theme.Color.Text,
				FontFace = Theme.Font.BodyStrong,
				Children = {
					Style.corner(Theme.Radius.Pill),
					Style.stroke(if gold then Theme.Color.GoldSoft else Theme.Color.Text, 1.5, 0.2),
					Style.padding(0, 8, 0, 8),
				},
			}),
		},
	})
end

local function clear(seat: number)
	local model = seats[seat]
	if model then
		model:Destroy()
		seats[seat] = nil
	end
end

-- A card lying on the felt: the art is a SurfaceGui on its top face.
local function newCard(cf: CFrame, face: number?, parent: Instance): BasePart
	local card = part({
		Name = "Card",
		Size = CARD,
		CFrame = cf,
		Color = if face then Color3.fromRGB(250, 247, 240) else Theme.Color.PurpleDeep,
		Material = Enum.Material.SmoothPlastic,
		Parent = parent,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.PixelsPerStud = CARD_PX
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.LightInfluence = 0.6
	gui.Parent = card
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromScale(1, 1)
	holder.BorderSizePixel = 0
	holder.Parent = gui
	if face then
		PlayingCard.face(holder, face)
	else
		PlayingCard.back(holder)
	end
	return card
end

-- Where a seat's life chips stand: beside the card area, on the felt.
local function lifeBase(area: BasePart): CFrame
	return area.CFrame * CFrame.new(area.Size.X / 2 + 0.5, area.Size.Y / 2, 0.1)
end

-- Chip `l` of a seat's stack: columns of 8, side by side.
local function lifeSlot(base: CFrame, l: number): CFrame
	local column = math.floor((l - 1) / 8)
	local level = (l - 1) % 8
	return base * CFrame.new(column * 0.85, 0.07 + level * 0.14, 0) * CFrame.Angles(0, 0, math.rad(90))
end

-- Draws one player's spot: cards (face down, or face up with `faces`), life chips,
-- a robot badge for AI, the claim bubble and the turn glow.
local function drawSeat(state, index: number, faces: { number }?)
	local p = state.players[index]
	local area = marker(`CardArea_{p.seat}`)
	clear(p.seat)
	if not area then
		return
	end
	local model = Instance.new("Model")
	model.Name = `Bluff_{p.seat}`
	local top = area.CFrame * CFrame.new(0, area.Size.Y / 2 + CARD.Y / 2 + 0.005, 0.05)
	local count = if faces then #faces else p.cards
	for c = 1, count do
		local offset = c - (count + 1) / 2
		local cf = top
			* CFrame.new(offset * 0.3, c * 0.004, math.abs(offset) * 0.03)
			* CFrame.Angles(0, math.rad(-offset * 7), 0)
		newCard(cf, faces and faces[c], model).Name = `Card{c}`
	end
	-- Match chips: black and gold, in their own model so hovering outlines just them.
	local base = lifeBase(area)
	local chips = Instance.new("Model")
	chips.Name = "MatchChips"
	chips:SetAttribute("HR_Seat", p.seat)
	for l = 1, p.lives do
		local chip = ChipStacks.newPiece(LIFE_VALUE)
		chip.Name = `Life{l}`
		chip.CFrame = lifeSlot(base, l)
		chip.Parent = chips
	end
	chips.Parent = model
	local anchor = tableSeats[p.seat]
	if p.bot and anchor then
		badge(model, anchor, BluffHud.BOT_EMOJI, 4.2, "Robot", false)
	end
	local claim = state.claim
	if claim and claim.by == index and not faces then
		badge(model, area, `{claim.count} × {CalledBluff.RANK_LETTERS[claim.rank]}`, 1.6, "Claim", true)
	end
	if state.turn == index and state.phase == "claim" and not revealing then
		local glow = Instance.new("Highlight")
		glow.FillTransparency = 1
		glow.OutlineColor = Theme.Color.Gold
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = model
	end
	model.Parent = folder
	seats[p.seat] = model
end

-- Anime-style chip steal: the camera punches in on the loser's stack, their top chip
-- rips up and flies to the taker's stack (camera chasing it), SLAMS down with a big
-- shake, everything on the table jumps, and the taker's chips float back up into their
-- stack one by one, glowing.
local function sparkle(at: BasePart, count: number, color: Color3)
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	burst.Rate = 0
	burst.Lifetime = NumberRange.new(0.4, 0.8)
	burst.Speed = NumberRange.new(4, 9)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Size = NumberSequence.new(0.4, 0)
	burst.Color = ColorSequence.new(color)
	burst.LightEmission = 1
	burst.Parent = at
	burst:Emit(count)
	task.delay(1.2, function()
		burst:Destroy()
	end)
end

local function shot(focus: () -> Vector3, distance: number, height: number, fov: number, ease: number)
	RoomCamera.setShot({
		get = function()
			local p = focus()
			local out = Vector3.new(p.X, 0, p.Z)
			out = if out.Magnitude > 0.1 then out.Unit else Vector3.new(0, 0, 1)
			return CFrame.lookAt(p + out * distance + Vector3.new(0, height, 0), p)
		end,
		fov = fov,
		ease = ease,
	})
end

-- Everything on the felt hops (cards and chips), then settles.
-- A seat's pieces on the felt: its cards and its match chips.
local function pieces(model: Model): { Instance }
	local list = model:GetChildren()
	local chips = model:FindFirstChild("MatchChips")
	if chips then
		for _, c in chips:GetChildren() do
			table.insert(list, c)
		end
	end
	return list
end

local function chipsOf(model: Model): Instance
	return model:FindFirstChild("MatchChips") or model
end

local function tableJolt(except: Instance?)
	for _, model in seats do
		for _, piece in pieces(model) do
			if piece:IsA("BasePart") and piece ~= except then
				local home = piece.CFrame
				local hop = home
					* CFrame.new(
						(math.random() - 0.5) * 0.08,
						0.12 + math.random() * 0.15,
						(math.random() - 0.5) * 0.08
					)
					* CFrame.Angles((math.random() - 0.5) * 0.25, 0, (math.random() - 0.5) * 0.25)
				local up =
					TweenService:Create(piece, TweenInfo.new(0.08, Enum.EasingStyle.Quad), { CFrame = hop })
				up:Play()
				up.Completed:Once(function()
					TweenService:Create(
						piece,
						TweenInfo.new(0.35, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
						{ CFrame = home }
					):Play()
				end)
			end
		end
	end
end

-- The taker's chips burst up and float back into their stack one by one.
local function rebuild(model: Model)
	local chips = {}
	for _, piece in chipsOf(model):GetChildren() do
		local level = tonumber(string.match(piece.Name, "^Life(%d+)$"))
		if level and piece:IsA("BasePart") then
			table.insert(chips, { part = piece, level = level, home = piece.CFrame })
		end
	end
	table.sort(chips, function(a, b)
		return a.level < b.level
	end)
	for i, c in chips do
		local away = c.home
			* CFrame.new(0.4 + math.random() * 0.9, (math.random() - 0.5) * 1.6, (math.random() - 0.5) * 1.6)
			* CFrame.Angles(math.random() * 3, math.random() * 3, 0)
		c.part.CFrame = away
		local glow = Instance.new("Highlight")
		glow.FillColor = Theme.Color.Purple
		glow.FillTransparency = 0.3
		glow.OutlineColor = Theme.Color.PurpleSoft
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = c.part
		task.delay(0.12 + i * 0.05, function()
			if not c.part.Parent then
				return
			end
			local back = TweenService:Create(
				c.part,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ CFrame = c.home }
			)
			back:Play()
			back.Completed:Once(function()
				glow:Destroy()
			end)
		end)
	end
end

local function moveChip(fromSeat: number, toSeat: number)
	local model = seats[fromSeat]
	local target = seats[toSeat]
	local area = marker(`CardArea_{toSeat}`)
	if not (model and area) then
		return
	end
	local top, topLevel = nil, 0
	for _, child in chipsOf(model):GetChildren() do
		local level = tonumber(string.match(child.Name, "^Life(%d+)$"))
		if level and level > topLevel then
			top, topLevel = child, level
		end
	end
	if not top then
		return
	end
	local count = 0
	if target then
		for _, child in chipsOf(target):GetChildren() do
			if string.match(child.Name, "^Life%d+$") then
				count += 1
			end
		end
	end
	top.Name = "Moving"
	top.Parent = folder
	local landing = lifeSlot(lifeBase(area), count + 1)
	local chip = top :: BasePart

	-- 1. Punch in on the loser's stack.
	shot(function()
		return chip.Position
	end, 3.2, 1.6, 42, 14)
	task.wait(0.35)
	-- 2. Rip it up with a spin.
	local high = chip.CFrame * CFrame.new(1.6, 0, 0) * CFrame.Angles(math.rad(200), 0, 0)
	local rip = TweenService:Create(
		chip,
		TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ CFrame = high }
	)
	rip:Play()
	sparkle(chip, 10, Theme.Color.PurpleSoft)
	rip.Completed:Wait()
	-- 3. Fly over the taker's stack (the camera chases it).
	local above = landing * CFrame.new(2.4, 0, 0) * CFrame.Angles(math.rad(360), 0, 0)
	shot(function()
		return chip.Position
	end, 4, 2.2, 48, 10)
	local fly = TweenService:Create(
		chip,
		TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ CFrame = above }
	)
	fly:Play()
	fly.Completed:Wait()
	-- 4. SLAM.
	shot(function()
		return landing.Position
	end, 3, 1.3, 36, 22)
	local slam = TweenService:Create(
		chip,
		TweenInfo.new(0.12, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
		{ CFrame = landing }
	)
	slam:Play()
	slam.Completed:Wait()
	RoomCamera.kick(0.35, 0.45)
	sparkle(chip, 30, Theme.Color.GoldSoft)
	local ring = part({
		Name = "Shockwave",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.02, 0.6, 0.6),
		CFrame = CFrame.new(landing.Position - Vector3.new(0, 0.06, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Theme.Color.GoldSoft,
		Material = Enum.Material.Neon,
		Transparency = 0.2,
		Parent = folder,
	})
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad), {
		Size = Vector3.new(0.02, 5, 5),
		Transparency = 1,
	}):Play()
	task.delay(0.5, function()
		ring:Destroy()
	end)
	if target and target.Parent then
		chip.Name = `Life{count + 1}`
		chip.Parent = chipsOf(target)
	else
		chip:Destroy()
	end
	tableJolt(chip)
	-- 5. The stack builds itself back up.
	task.wait(0.25)
	if target and target.Parent then
		rebuild(target)
	end
	task.wait(0.9)
	RoomCamera.setShot(nil)
end

local lastState = nil

---------------------------------------------------------------- House Prize pile

local PRIZE_PER_PIECE = 50 -- one gold chip on the felt per 50 of prize
local pile: Model? = nil
local pileAmount = 0
local pileLucky = false
local shownRound = 0

local function tableCentre(): CFrame?
	local sum, n, y = Vector3.zero, 0, 0
	for i = 1, 9 do
		local area = marker(`CardArea_{i}`)
		if area then
			sum += area.Position
			y = area.Position.Y + area.Size.Y / 2
			n += 1
		end
	end
	if n == 0 then
		return nil
	end
	local c = sum / n
	return CFrame.new(c.X, y, c.Z)
end

local function trayStart(): CFrame?
	local tray = marker("ChipTray")
	local centre = tableCentre()
	if not (tray and centre) then
		return centre
	end
	-- Just in front of the dealer's tray, on the felt.
	local from = tray.Position:Lerp(centre.Position, 0.18)
	return CFrame.new(from.X, centre.Y, from.Z)
end

local function clearPile()
	if pile then
		pile:Destroy()
		pile = nil
	end
	pileAmount = 0
end

-- Builds the pile (gold chips in short towers around a root) for `amount`.
local function buildPile(at: CFrame, amount: number, lucky: boolean)
	clearPile()
	local model = Instance.new("Model")
	model.Name = "HousePrize"
	local root = part({
		Name = "Root",
		Size = Vector3.new(2.6, 0.05, 2.6),
		CFrame = at,
		Transparency = 1,
		Parent = model,
	})
	model.PrimaryPart = root
	local count = math.clamp(math.floor(amount / PRIZE_PER_PIECE), 2, 24)
	local towers = math.clamp(math.ceil(count / 5), 1, 6)
	for i = 1, count do
		local t = (i - 1) % towers
		local level = (i - 1) // towers
		local angle = t / towers * math.pi * 2
		local r = if towers == 1 then 0 else 0.55
		local chip = ChipStacks.newPiece(1000)
		chip.CanQuery = false
		chip.Anchored = true
		chip.CFrame = at
			* CFrame.new(math.cos(angle) * r, 0.07 + level * 0.14, math.sin(angle) * r)
			* CFrame.Angles(0, i * 0.9, 0)
			* CFrame.Angles(0, 0, math.rad(90))
		chip.Parent = model
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = chip
		weld.Parent = chip
		chip.Anchored = false
	end
	local light = Instance.new("PointLight")
	light.Color = if lucky then Color3.fromRGB(190, 140, 255) else Color3.fromRGB(255, 214, 120)
	light.Range = 9
	light.Brightness = if lucky then 3 else 1.6
	light.Parent = root
	local shine = Instance.new("ParticleEmitter")
	shine.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	shine.Rate = if lucky then 14 else 5
	shine.Lifetime = NumberRange.new(0.6, 1.2)
	shine.Speed = NumberRange.new(0.6, 1.6)
	shine.SpreadAngle = Vector2.new(60, 60)
	shine.Size = NumberSequence.new(0.25, 0)
	shine.Color = ColorSequence.new(light.Color)
	shine.LightEmission = 1
	shine.EmissionDirection = Enum.NormalId.Top
	shine.Parent = root
	local tag = badge(
		model,
		root,
		if lucky then `✦ LUCKY · {amount}` else `HOUSE PRIZE · {amount}`,
		1.9,
		"PrizeTag",
		true
	)
	tag.Size = UDim2.fromOffset(220, 30)
	if lucky then
		local label = tag:FindFirstChildOfClass("TextLabel")
		if label then
			label.BackgroundColor3 = Theme.Color.Purple
			label.TextColor3 = Theme.Color.Text
		end
	end
	model.Parent = folder
	pile = model
	pileAmount = amount
	pileLucky = lucky
end

-- Slides the pile from `from` to `to` with weight: a slow start, a glide, friction,
-- then a small bump and wobble as it settles.
local function slidePile(from: CFrame, to: CFrame, duration: number)
	local model = pile
	if not model or not model.PrimaryPart then
		return
	end
	local root = model.PrimaryPart :: BasePart
	root.Anchored = true
	root.CFrame = from
	local value = Instance.new("CFrameValue")
	value.Value = from
	value.Changed:Connect(function(cf)
		if root.Parent then
			root.CFrame = cf
		end
	end)
	local push = TweenService:Create(
		value,
		TweenInfo.new(duration, Enum.EasingStyle.Quart, Enum.EasingDirection.InOut),
		{ Value = to }
	)
	push:Play()
	push.Completed:Wait()
	value:Destroy()
	if not root.Parent then
		return
	end
	-- Settle: a little hop and wobble.
	root.CFrame = to * CFrame.new(0, 0.06, 0) * CFrame.Angles(math.rad(3), 0, math.rad(-2))
	TweenService
		:Create(
			root,
			TweenInfo.new(0.35, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
			{ CFrame = to }
		)
		:Play()
end

-- Every state: keep the pile in the middle, rebuild it if the prize changes, and slide
-- it in from the tray when the match starts.
local function updatePile(state)
	if not (state and state.active) then
		if pile and not pile:GetAttribute("Leaving") then
			clearPile()
		end
		shownRound = 0
		return
	end
	if state.phase == "over" then
		return -- Bluff_Prize slides it away
	end
	local centre = tableCentre()
	local amount = state.prize or 0
	if not centre or amount <= 0 then
		return
	end
	local newRound = shownRound == 0 -- the pile slides in once, when the match starts
	if not newRound and pile and pileAmount == amount and pileLucky == (state.lucky == true) then
		return
	end
	shownRound = state.round
	local from = if newRound then trayStart() or centre else centre
	buildPile(from, amount, state.lucky == true)
	if newRound then
		task.spawn(function()
			slidePile(from, centre, 1.1)
			RoomCamera.kick(0.12, 0.2)
		end)
	end
end

local function onPrize(data)
	if type(data) ~= "table" or not pile then
		return
	end
	local area = marker(`CardArea_{data.seat}`)
	local centre = tableCentre()
	if not (area and centre) then
		return
	end
	local model = pile
	model:SetAttribute("Leaving", true)
	pile = nil
	local goal = area.CFrame * CFrame.new(0, area.Size.Y / 2, -(area.Size.Z / 2 + 0.4))
	goal = CFrame.new(goal.Position)
	task.spawn(function()
		pile = model
		slidePile(centre, goal, 1.4)
		pile = nil
		local root = model.PrimaryPart
		if root then
			sparkle(root, 40, Theme.Color.GoldSoft)
		end
		RoomCamera.kick(0.25, 0.3)
		task.wait(2.2)
		model:Destroy()
	end)
	local me = lastState and lastState.you
	local mine = lastState and me and lastState.players[me] and lastState.players[me].seat == data.seat
	if mine and data.paid then
		Toast.show(
			`You won! +{data.amount + (data.kept or 0)} chips (House Prize {data.amount} + {data.kept or 0} match chips)`,
			"success",
			6
		)
	elseif mine and data.solo then
		Toast.show("You won! Solo House Prizes are used up for this hour.", "info", 5)
	elseif not mine then
		Toast.show(`{data.name} wins the House Prize ({data.amount} chips).`, "info", 4)
	end
end

local function drawAll(state)
	lastState = state
	for seat in seats do
		clear(seat)
	end
	if not (state and state.active) then
		return
	end
	for i in state.players do
		drawSeat(state, i, nil)
	end
end

local function onReveal(data)
	if type(data) ~= "table" or not lastState then
		return
	end
	BluffHud.onReveal(data, lastState.you)
	revealing = true
	for i, hand in data.hands do
		local player = lastState.players[i]
		if player then
			drawSeat(lastState, i, hand)
			-- Cards flip face up one after another.
			local model = seats[player.seat]
			if model then
				local n = 0
				for _, card in model:GetChildren() do
					if card:IsA("BasePart") and string.sub(card.Name, 1, 4) == "Card" then
						n += 1
						local goal = card.CFrame
						card.CFrame = goal * CFrame.new(0, 0.5, 0) * CFrame.Angles(0, 0, math.rad(180))
						TweenService:Create(
							card,
							TweenInfo.new(
								0.4,
								Enum.EasingStyle.Back,
								Enum.EasingDirection.Out,
								0,
								false,
								n * 0.06
							),
							{ CFrame = goal }
						):Play()
					end
				end
			end
		end
	end
	local losing = lastState.players[data.loser]
	local taking = lastState.players[data.taker]
	if losing and taking then
		task.delay(1.4, function()
			local ok, err = pcall(moveChip, losing.seat, taking.seat)
			if not ok then
				RoomCamera.setShot(nil)
				warn(`[HR:Bluff] chip move failed: {err}`)
			end
		end)
	end
	-- Light up the matching cards one by one, in time with the count on screen.
	local claim = data.claim
	local lit = 0
	for i, hand in data.hands do
		local player = lastState.players[i]
		local model = player and seats[player.seat]
		if model then
			for c, card in hand do
				local rank = CalledBluff.rankOf(card)
				local part = model:FindFirstChild(`Card{c}`)
				if part and (rank == claim.rank or rank == CalledBluff.WILD) then
					lit += 1
					task.delay(0.5 + lit * 0.16, function()
						if not part.Parent then
							return
						end
						local glow = Instance.new("Highlight")
						glow.FillColor = Theme.Color.Gold
						glow.FillTransparency = 0.55
						glow.OutlineColor = Theme.Color.GoldSoft
						glow.DepthMode = Enum.HighlightDepthMode.Occluded
						glow.Parent = part
						TweenService:Create(
							part,
							TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
							{ CFrame = part.CFrame + Vector3.new(0, 0.18, 0) }
						):Play()
					end)
				end
			end
		end
	end
	-- Short line in the chat area for anyone who missed it.
	local loser = data.names[data.loser] or "?"
	local taker = data.names[data.taker] or "?"
	Toast.show(`{loser} loses a chip to {taker}{if data.eliminated then " and is out" else ""}.`, "info", 4)
	task.delay(4.6, function()
		revealing = false
		drawAll(lastState)
	end)
end

function CalledBluffTable.start(roomMap: Model, context, rail)
	map = roomMap
	tableSeats = context.tableSeats
	folder = Instance.new("Folder")
	folder.Name = "HR_CalledBluff"
	folder.Parent = workspace

	NetClient.on("Bluff_State", function(state)
		if type(state) ~= "table" then
			return
		end
		BluffHud.render(state)
		BluffBoard.render(state)
		updatePile(state)
		if not revealing then
			drawAll(state)
		else
			lastState = state
		end
	end)
	NetClient.on("Bluff_Reveal", onReveal)
	NetClient.on("Bluff_Prize", onPrize)
	-- Hover (or click) a player's match chips to see how many they have.
	ChipStacks.addHover(folder, function(hit: BasePart)
		local chips = hit:FindFirstAncestor("MatchChips")
		if not (chips and lastState and lastState.players) then
			return nil
		end
		local seat = chips:GetAttribute("HR_Seat")
		for i, p in lastState.players do
			if p.seat == seat then
				local top, level = nil, 0
				for _, c in chips:GetChildren() do
					local l = tonumber(string.match(c.Name, "^Life(%d+)$"))
					if l and l > level and c:IsA("BasePart") then
						top, level = c, l
					end
				end
				local whose = if lastState.you == i then "Your" else `{p.name}'s`
				return chips, top, `{whose} match chips\n{p.lives * (lastState.chipValue or 1)}`
			end
		end
		return nil
	end)

	if rail then
		local button = rail:add("CalledBluff", "star", "Play Called Bluff (or tag in)", 4)
		button.Activated:Connect(function()
			local running = lastState and lastState.active
			if running and lastState.you ~= nil then
				Toast.show("You're already in this match.", "info", 3)
				return
			end
			-- A match is on: tag in for an AI player. Otherwise start one.
			local ok, result = pcall(NetClient.invoke, if running then "Bluff_TagIn" else "Bluff_Start")
			if not (ok and type(result) == "table" and result.ok) then
				Toast.show(
					if ok
							and type(result) == "table"
							and result.message
						then result.message
						else "Couldn't start a match.",
					"error",
					4
				)
			end
		end)
	end
end

return CalledBluffTable
