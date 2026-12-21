--!nonstrict
-- Called Bluff in the 3D room: for every player in the match, face-down cards and a
-- stack of life chips at their seat's card area, a robot badge floating over the
-- seats played by AI (no avatar, ayds), a gold claim bubble over whoever made the
-- last claim, and a cards-up reveal after a call. Also the left-rail button that
-- starts a match. Draws only what the server sends (Bluff_State / Bluff_Reveal).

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

local CalledBluffTable = {}

local CARD = Vector3.new(0.5, 0.02, 0.7) -- a real card's 5:7
local CARD_PX = 200 -- SurfaceGui pixels per stud for the card art
local LIFE_VALUE = 500 -- purple chips for lives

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
	local base = lifeBase(area)
	for l = 1, p.lives do
		local chip = ChipStacks.newPiece(LIFE_VALUE)
		chip.Name = `Life{l}`
		chip.CanQuery = false
		chip.CFrame = lifeSlot(base, l)
		chip.Parent = model
	end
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

-- The loser's top chip lifts and slides across the felt onto the taker's stack.
local function moveChip(fromSeat: number, toSeat: number)
	local model = seats[fromSeat]
	local target = seats[toSeat]
	local area = marker(`CardArea_{toSeat}`)
	if not (model and area) then
		return
	end
	local top, topLevel = nil, 0
	for _, child in model:GetChildren() do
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
		for _, child in target:GetChildren() do
			if string.match(child.Name, "^Life%d+$") then
				count += 1
			end
		end
	end
	top.Name = "Moving"
	top.Parent = folder
	local landing = lifeSlot(lifeBase(area), count + 1)
	local lift = top.CFrame + Vector3.new(0, 0.8, 0)
	local up = TweenService:Create(top, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { CFrame = lift })
	up:Play()
	up.Completed:Once(function()
		local slide = TweenService:Create(
			top,
			TweenInfo.new(0.9, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ CFrame = landing }
		)
		slide:Play()
		slide.Completed:Once(function()
			local burst = Instance.new("ParticleEmitter")
			burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			burst.Rate = 0
			burst.Lifetime = NumberRange.new(0.4, 0.8)
			burst.Speed = NumberRange.new(3, 6)
			burst.SpreadAngle = Vector2.new(180, 180)
			burst.Size = NumberSequence.new(0.35, 0)
			burst.Color = ColorSequence.new(Theme.Color.GoldSoft)
			burst.LightEmission = 1
			burst.Parent = top
			burst:Emit(18)
			task.delay(1, function()
				burst:Destroy()
			end)
			if target and target.Parent then
				top.Name = `Life{count + 1}`
				top.Parent = target
			else
				top:Destroy()
			end
		end)
	end)
end

local lastState = nil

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
		task.delay(1.4, moveChip, losing.seat, taking.seat)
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
		if not revealing then
			drawAll(state)
		else
			lastState = state
		end
	end)
	NetClient.on("Bluff_Reveal", onReveal)

	if rail then
		local button = rail:add("CalledBluff", "star", "Play Called Bluff at the table", 4)
		button.Activated:Connect(function()
			if lastState and lastState.active then
				Toast.show("A match is already running at the table.", "info", 3)
				return
			end
			local ok, result = pcall(NetClient.invoke, "Bluff_Start")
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
