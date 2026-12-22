--!nonstrict
-- Hot Streak in the 3D room: the discard pile in the middle of the felt (the top few
-- cards, slightly turned) and the draw pile beside it; face-down cards at each player's
-- card area; a robot badge over AI seats; and each player's STREAK: a floating "🔥 n"
-- over their chair, fire behind it that grows with the streak, and chips orbiting them
-- from a streak of 3. Played cards fly from the player's spot to the pile and slam down.
-- Also the left-rail button that starts a match (or tags in). Draws only what the
-- server sends (Streak_State / Streak_Played).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.UI.Core.Create)
local Style = require(script.Parent.Parent.UI.Core.Style)
local Toast = require(script.Parent.Parent.UI.Components.Toast)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local HotStreakHud = require(script.Parent.Parent.UI.Screens.HotStreakHud)
local BluffBoard = require(script.Parent.Parent.UI.Screens.BluffBoard)
local ChipStacks = require(script.Parent.ChipStacks)
local RoomCamera = require(script.Parent.RoomCamera)

local HotStreakTable = {}

local CARD = Vector3.new(0.5, 0.02, 0.7)
local CARD_PX = 200
local ORBIT_VALUE = 25

local map: Model
local tableSeats: { BasePart }
local folder: Folder
local pileFolder: Folder
local seatModels: { [number]: Model } = {} -- seat -> cards + badge
local fires: { [number]: any } = {} -- seat -> { anchor, fire, sparks, label, orbit = { parts } }
local lastState = nil
local flying = false -- a play is landing: hold the pile redraw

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
		PlayingCard.standard(holder, face)
	else
		PlayingCard.back(holder)
	end
	return card
end

-- The middle of the felt, on its top surface.
local function centre(): CFrame
	local tableModel = map:FindFirstChild("Table")
	local felt = tableModel and tableModel:FindFirstChild("FeltCentre")
	if felt and felt:IsA("BasePart") then
		return CFrame.new(felt.Position.X, felt.Position.Y + felt.Size.X / 2 + 0.012, felt.Position.Z)
	end
	return CFrame.new(0, 4, 0)
end

local function areaTop(seat: number): CFrame?
	local area = marker(`CardArea_{seat}`)
	return area and area.CFrame * CFrame.new(0, area.Size.Y / 2 + CARD.Y / 2 + 0.005, 0.05)
end

local function badge(parent: Instance, adornee: BasePart, text: string, offset: number, name: string)
	return Create("BillboardGui", {
		Name = name,
		Adornee = adornee,
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(120, 34),
		StudsOffsetWorldSpace = Vector3.new(0, offset, 0),
		MaxDistance = 140,
		Parent = parent,
		Children = {
			Create("TextLabel", {
				Name = "Text",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(30, 30),
				BackgroundColor3 = Theme.Color.Base,
				BackgroundTransparency = 0.1,
				Text = text,
				TextSize = 17,
				TextColor3 = Theme.Color.Text,
				FontFace = Theme.Font.BodyStrong,
				Children = {
					Style.corner(Theme.Radius.Pill),
					Style.stroke(Theme.Color.Text, 1.5, 0.2),
					Style.padding(0, 8, 0, 8),
				},
			}),
		},
	})
end

local function drawPile(state)
	pileFolder:ClearAllChildren()
	if not (state and state.active and state.pile) then
		return
	end
	local base = centre()
	for i, card in state.pile do
		-- Each card a little turned, the same way every time.
		local turn = math.sin(card * 3.7) * 0.5
		local shift = Vector3.new(math.sin(card * 1.3) * 0.08, i * 0.022, math.cos(card * 2.1) * 0.08)
		newCard(base * CFrame.new(shift) * CFrame.Angles(0, turn, 0), card, pileFolder)
	end
	-- Draw pile beside it.
	local deck = math.clamp(math.ceil((state.deck or 0) / 4), 0, 12)
	for d = 1, deck do
		newCard(base * CFrame.new(-1.1, d * 0.022, 0) * CFrame.Angles(0, 0.15, 0), nil, pileFolder)
	end
end

local function clearSeat(seat: number)
	local model = seatModels[seat]
	if model then
		model:Destroy()
		seatModels[seat] = nil
	end
end

local function drawSeat(state, index: number)
	local p = state.players[index]
	clearSeat(p.seat)
	local top = areaTop(p.seat)
	if not top then
		return
	end
	local model = Instance.new("Model")
	model.Name = `Streak_{p.seat}`
	local count = math.min(p.cards, 14)
	for c = 1, count do
		local offset = c - (count + 1) / 2
		local cf = top
			* CFrame.new(offset * 0.22, c * 0.004, math.abs(offset) * 0.02)
			* CFrame.Angles(0, math.rad(-offset * 5), 0)
		newCard(cf, nil, model)
	end
	local anchor = tableSeats[p.seat]
	if p.bot and anchor then
		badge(model, anchor, "🤖", 4.2, "Robot")
	end
	if state.turn == index and state.phase == "play" then
		local glow = Instance.new("Highlight")
		glow.FillTransparency = 1
		glow.OutlineColor = Theme.Color.Gold
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = model
	end
	model.Parent = folder
	seatModels[p.seat] = model
end

---------------------------------------------------------------- streak fire

local function fireFor(seat: number)
	local existing = fires[seat]
	if existing then
		return existing
	end
	local chair = tableSeats[seat]
	if not chair then
		return nil
	end
	-- Behind the chair (the chair faces the table).
	local back = chair.Position - chair.CFrame.LookVector * 1.6 + Vector3.new(0, 1.2, 0)
	local anchor = part({
		Name = `StreakFire_{seat}`,
		Size = Vector3.new(1, 1, 1),
		Transparency = 1,
		CFrame = CFrame.new(back),
		Parent = folder,
	})
	local fire = Instance.new("Fire")
	fire.Enabled = false
	fire.Color = Color3.fromRGB(255, 120, 30)
	fire.SecondaryColor = Color3.fromRGB(255, 210, 80)
	fire.Parent = anchor
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 200, 90), Color3.fromRGB(255, 90, 30))
	sparks.LightEmission = 1
	sparks.Lifetime = NumberRange.new(0.8, 1.6)
	sparks.Speed = NumberRange.new(3, 6)
	sparks.SpreadAngle = Vector2.new(25, 25)
	sparks.Size = NumberSequence.new(0.35, 0)
	sparks.Acceleration = Vector3.new(0, 4, 0)
	sparks.Rate = 0
	sparks.Parent = anchor
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 50)
	light.Range = 10
	light.Brightness = 0
	light.Parent = anchor
	local label = badge(folder, chair, "", 5.6, `Streak_{seat}`)
	label.Enabled = false
	local text = label.Text
	text.BackgroundColor3 = Color3.fromRGB(40, 16, 8)
	text.TextColor3 = Color3.fromRGB(255, 190, 80)
	text.UIStroke.Color = Color3.fromRGB(255, 120, 30)
	local entry = {
		chair = chair,
		anchor = anchor,
		fire = fire,
		sparks = sparks,
		light = light,
		label = label,
		orbit = {},
		streak = 0,
	}
	fires[seat] = entry
	return entry
end

local function setOrbit(entry, count: number)
	while #entry.orbit < count do
		local chip = ChipStacks.newPiece(ORBIT_VALUE)
		chip.CanQuery = false
		chip.Parent = folder
		table.insert(entry.orbit, chip)
	end
	while #entry.orbit > count do
		local chip = table.remove(entry.orbit)
		if chip then
			chip:Destroy()
		end
	end
end

local function setStreak(seat: number, streak: number)
	local entry = fireFor(seat)
	if not entry then
		return
	end
	local grew = streak > entry.streak
	entry.streak = streak
	entry.fire.Enabled = streak >= 1
	entry.fire.Size = math.min(4 + streak * 2.2, 20)
	entry.fire.Heat = math.min(6 + streak * 2, 25)
	entry.fire.SecondaryColor = if streak >= 8
		then Color3.fromRGB(150, 200, 255)
		else Color3.fromRGB(255, 210, 80)
	entry.sparks.Rate = if streak >= 5 then 10 + streak * 3 else 0
	entry.light.Brightness = if streak >= 1 then math.min(0.6 + streak * 0.35, 4) else 0
	entry.label.Enabled = streak >= 1
	entry.label.Text.Text = `🔥 {streak}`
	setOrbit(entry, if streak >= 8 then 10 elseif streak >= 5 then 6 elseif streak >= 3 then 3 else 0)
	if grew and streak >= 1 then
		local scale = entry.label.Text:FindFirstChildOfClass("UIScale")
			or Create("UIScale", { Parent = entry.label.Text })
		scale.Scale = 1.7
		TweenService
			:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
			:Play()
		entry.sparks:Emit(12 + streak * 2)
	end
end

local function clearFires()
	for seat, entry in fires do
		setOrbit(entry, 0)
		entry.anchor:Destroy()
		entry.label:Destroy()
		fires[seat] = nil
	end
end

---------------------------------------------------------------- state and plays

local function boardState(state)
	if not (state and state.active) then
		return { active = false }
	end
	local players = {}
	for i, p in state.players do
		players[i] = {
			id = p.id,
			name = p.name,
			bot = p.bot,
			cards = p.cards,
			lives = 1,
			line = `{p.score} pts · {p.chips} chips{if p.streak > 0 then ` · 🔥{p.streak}` else ""}`,
		}
	end
	return {
		active = true,
		players = players,
		you = state.you,
		turn = state.turn,
		phase = if state.phase == "play" then "claim" else state.phase,
	}
end

local function drawAll(state)
	lastState = state
	for seat in seatModels do
		clearSeat(seat)
	end
	if not (state and state.active) then
		clearFires()
		pileFolder:ClearAllChildren()
		return
	end
	local inMatch = {}
	for i, p in state.players do
		drawSeat(state, i)
		inMatch[p.seat] = true
		setStreak(p.seat, p.streak)
	end
	for seat, entry in fires do
		if not inMatch[seat] then
			setOrbit(entry, 0)
			entry.anchor:Destroy()
			entry.label:Destroy()
			fires[seat] = nil
		end
	end
	if not flying then
		drawPile(state)
	end
end

local function onPlayed(data)
	if type(data) ~= "table" then
		return
	end
	HotStreakHud.onPlayed(data)
	if data.kind ~= "play" or type(data.cards) ~= "table" then
		return
	end
	local from = areaTop(data.seat)
	if not from then
		return
	end
	flying = true
	local base = centre()
	local n = #data.cards
	for c, card in data.cards do
		local start = from * CFrame.new((c - (n + 1) / 2) * 0.3, 0.2, 0)
		local goal = base * CFrame.new(0, 0.3 + c * 0.03, 0) * CFrame.Angles(0, math.sin(card * 3.7) * 0.5, 0)
		local piece = newCard(start, card, folder)
		local peak = start:Lerp(goal, 0.5)
			* CFrame.new(0, 2.2 + n * 0.3, 0)
			* CFrame.Angles(0, 0, math.rad(25))
		task.delay((c - 1) * 0.07, function()
			local up = TweenService:Create(
				piece,
				TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = peak }
			)
			up:Play()
			up.Completed:Wait()
			local down = TweenService:Create(
				piece,
				TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = goal * CFrame.new(0, -0.28, 0) }
			)
			down:Play()
			down.Completed:Wait()
			if c == n then
				-- Slam: harder for bigger sets.
				RoomCamera.kick(0.12 + n * 0.1, 0.25 + n * 0.05)
				local dust = Instance.new("ParticleEmitter")
				dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
				dust.Color = ColorSequence.new(Color3.fromRGB(230, 210, 255))
				dust.Transparency = NumberSequence.new(0.6, 1)
				dust.Size = NumberSequence.new(0.6, 2.2)
				dust.Lifetime = NumberRange.new(0.4, 0.7)
				dust.Speed = NumberRange.new(4, 7)
				dust.SpreadAngle = Vector2.new(180, 0)
				dust.Rate = 0
				dust.Parent = piece
				dust:Emit(10 + n * 8)
			end
			task.wait(0.5)
			piece:Destroy()
		end)
	end
	task.delay(0.07 * n + 0.5, function()
		flying = false
		drawPile(lastState)
	end)
end

function HotStreakTable.start(roomMap: Model, context, rail)
	map = roomMap
	tableSeats = context.tableSeats
	folder = Instance.new("Folder")
	folder.Name = "HR_HotStreak"
	folder.Parent = workspace
	pileFolder = Instance.new("Folder")
	pileFolder.Name = "Pile"
	pileFolder.Parent = folder

	local spin = 0
	RunService.RenderStepped:Connect(function(dt)
		spin += dt
		for _, entry in fires do
			local count = #entry.orbit
			if count > 0 then
				local centrePos = entry.chair.Position + Vector3.new(0, 2.6, 0)
				local speed = 1.2 + entry.streak * 0.12
				for k, chip in entry.orbit do
					local a = spin * speed + (k / count) * math.pi * 2
					local bob = math.sin(spin * 3 + k) * 0.25
					chip.CFrame = CFrame.new(
						centrePos + Vector3.new(math.cos(a) * 2.1, bob, math.sin(a) * 2.1)
					) * CFrame.Angles(a, 0, math.rad(90))
				end
			end
		end
	end)

	NetClient.on("Streak_State", function(state)
		if type(state) ~= "table" then
			return
		end
		HotStreakHud.render(state)
		if state.active or (lastState and lastState.active) then
			BluffBoard.render(boardState(state))
		end
		drawAll(state)
	end)
	NetClient.on("Streak_Played", onPlayed)
	NetClient.on("Streak_Forged", HotStreakHud.onForged)

	if rail then
		local button = rail:add("HotStreak", "sparkles", "Play Hot Streak (or tag in)", 5)
		button.Activated:Connect(function()
			local running = lastState and lastState.active
			if running and lastState.you ~= nil then
				Toast.show("You're already in this match.", "info", 3)
				return
			end
			local ok, result = pcall(NetClient.invoke, if running then "Streak_TagIn" else "Streak_Start")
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

return HotStreakTable
