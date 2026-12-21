--!nonstrict
-- Chip-shop drinks, drawn by every client:
--   * HR_Drink on a player = the drink they hold: a giant Draft Soda Pitcher or a huge
--     bottle of Sparkling Grape Juice, built from parts and welded to the right hand.
--   * Shop_Effect "sip" (click any empty part of the screen while holding one): a chug.
--     The drink goes up to the mouth, the head tips back and bobs with each swallow,
--     drops fly, the level drops (HR_DrinkSips of the drink's `sips`) and a face pops up.
--   * Shop_Effect "drink_toast": the drink goes up high with a clink.
-- Poses are real animations: KeyframeSequences built here and registered on this client
-- (KeyframeSequenceProvider), so nothing has to be uploaded. They need an R15 avatar;
-- R6 avatars just hold the drink. The server clears HR_Drink when the drink is finished.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local TweenService = game:GetService("TweenService")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)

local Drinks = {}

local DRINK_NAME = "HR_Glass"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
-- A short built-in chime, pitched up to sound like a glass clink.
local CLINK = "rbxasset://sounds/electronicpingshort.wav"

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is X; this stands it up
local GLASS = Color3.fromRGB(220, 228, 240)

---------------------------------------------------------------- building the drinks

local function piece(
	model: Model,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number?,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Transparency = transparency or 0
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.Parent = model
	return p
end

-- An upright cylinder standing at height y above the base, centred x studs sideways.
local function cylinder(
	model: Model,
	base: CFrame,
	x: number,
	y: number,
	height: number,
	diameter: number,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): Part
	return piece(
		model,
		base * CFrame.new(x, y + height / 2, 0) * UPRIGHT,
		Vector3.new(height, diameter, diameter),
		color,
		material,
		transparency,
		Enum.PartType.Cylinder
	)
end

local function fizz(parent: BasePart, color: Color3, rate: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARKLE
	e.Rate = rate
	e.Lifetime = NumberRange.new(0.5, 0.9)
	e.Speed = NumberRange.new(0.6, 1.2)
	e.SpreadAngle = Vector2.new(10, 10)
	e.EmissionDirection = Enum.NormalId.Right -- up, on an upright cylinder
	e.Size = NumberSequence.new(0.1, 0)
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Parent = parent
	return e
end

-- Each builder takes the base (bottom centre under the hand) and the fill level 0..1,
-- and returns the part at the drink's mouth.
local BUILDERS = {}

-- A big glass pitcher of draft soda with a foamy head and a handle.
BUILDERS.drink_soda = function(model: Model, base: CFrame, item, level: number)
	local H, D = 1.7, 1.05
	local soda = Color3.fromHex(item.colors[1])
	local foamColor = Color3.fromHex(item.colors[2])
	local x = 0 -- held out in front, facing the room
	cylinder(model, base, x, 0, 0.08, D, GLASS, Enum.Material.Glass, 0.3)
	cylinder(model, base, x, 0.08, H, D, GLASS, Enum.Material.Glass, 0.65)
	local fill = math.max(0.08, (H - 0.35) * level)
	cylinder(model, base, x, 0.1, fill, D - 0.1, soda, Enum.Material.Glass, 0.05)
	local foam = cylinder(model, base, x, 0.1 + fill, 0.24, D - 0.08, foamColor, Enum.Material.SmoothPlastic)
	fizz(foam, foamColor, 3)
	-- Handle on the hand side.
	local hx = x + D / 2 + 0.17
	piece(
		model,
		base * CFrame.new(hx, H * 0.5, 0),
		Vector3.new(0.14, H * 0.62, 0.16),
		GLASS,
		Enum.Material.Glass,
		0.25
	)
	for _, y in { H * 0.2, H * 0.8 } do
		piece(
			model,
			base * CFrame.new(hx - 0.1, y, 0),
			Vector3.new(0.3, 0.12, 0.16),
			GLASS,
			Enum.Material.Glass,
			0.25
		)
	end
	-- A pouring lip on the far side.
	piece(
		model,
		base * CFrame.new(x - D / 2 + 0.02, H + 0.02, 0) * CFrame.Angles(0, 0, math.rad(25)),
		Vector3.new(0.3, 0.06, 0.4),
		GLASS,
		Enum.Material.Glass,
		0.4
	)
	return foam
end

-- A huge dark bottle of sparkling grape juice with a gold foil top and a label.
BUILDERS.drink_grape = function(model: Model, base: CFrame, item, level: number)
	local H, D = 1.6, 0.82
	local grape = Color3.fromHex(item.colors[1])
	local gold = Color3.fromHex(item.colors[2])
	local bottle = Color3.fromRGB(28, 60, 40)
	local x = 0
	cylinder(model, base, x, 0, H, D, bottle, Enum.Material.Glass, 0.45)
	local fill = math.max(0.08, (H - 0.1) * level)
	local juice = cylinder(model, base, x, 0.05, fill, D - 0.1, grape, Enum.Material.Neon, 0.25)
	fizz(juice, Color3.fromRGB(230, 210, 255), 8)
	local light = Instance.new("PointLight")
	light.Color = grape
	light.Range = 5
	light.Brightness = 0.7
	light.Parent = juice
	-- Label band with a gold stripe.
	cylinder(
		model,
		base,
		x,
		H * 0.3,
		H * 0.32,
		D + 0.02,
		Color3.fromRGB(24, 22, 28),
		Enum.Material.SmoothPlastic
	)
	cylinder(model, base, x, H * 0.3 + H * 0.13, 0.06, D + 0.03, gold, Enum.Material.Metal)
	-- Shoulder, neck and foil.
	cylinder(model, base, x, H, 0.25, D * 0.7, bottle, Enum.Material.Glass, 0.45)
	cylinder(model, base, x, H + 0.25, 0.55, D * 0.36, bottle, Enum.Material.Glass, 0.45)
	return cylinder(model, base, x, H + 0.55, 0.32, D * 0.4, gold, Enum.Material.Metal)
end

-- The hand's height above the drink's base for each drink (where it grips), before SIZE.
local GRIP = { drink_soda = 0.85, drink_grape = 0.75 }
-- Drinks are drawn this much larger than built, so they read big from the room camera.
local SIZE = 1.6

---------------------------------------------------------------- animations

-- A pose of the right arm and head: degrees the upper arm lifts forward, the elbow bends,
-- the head tips back and the upper body leans back.
type ArmPose = { lift: number, bend: number, tip: number, lean: number }

local HOLD: ArmPose = { lift = 35, bend = 75, tip = 0, lean = 0 } -- drink in front of the chest
local UP: ArmPose = { lift = 95, bend = 150, tip = 32, lean = 10 } -- tipped up at the mouth
local SWALLOW: ArmPose = { lift = 100, bend = 155, tip = 42, lean = 14 } -- head back further
local RAISE: ArmPose = { lift = 160, bend = 10, tip = 10, lean = 4 } -- the Toast: held high

local function rad(d: number): CFrame
	return CFrame.Angles(math.rad(d), 0, 0)
end

local function addPose(parent: Instance, name: string, cf: CFrame): Instance
	local p = Instance.new("Pose")
	p.Name = name
	p.CFrame = cf
	p.Weight = 1
	p.EasingStyle = Enum.PoseEasingStyle.Cubic
	p.EasingDirection = Enum.PoseEasingDirection.InOut
	if parent:IsA("Keyframe") then
		parent:AddPose(p)
	else
		(parent :: any):AddSubPose(p)
	end
	return p
end

-- One keyframe of the R15 joints this uses (others are left to the sitting animation).
local function keyframe(sequence: KeyframeSequence, time: number, pose: ArmPose)
	local frame = Instance.new("Keyframe")
	frame.Time = time
	local root = addPose(frame, "HumanoidRootPart", CFrame.identity)
	local lower = addPose(root, "LowerTorso", CFrame.identity)
	local upper = addPose(lower, "UpperTorso", rad(pose.lean))
	addPose(upper, "Head", rad(pose.tip))
	local arm = addPose(upper, "RightUpperArm", rad(pose.lift))
	addPose(arm, "RightLowerArm", rad(pose.bend))
	frame.Parent = sequence
end

local function register(frames: { { any } }, loop: boolean, priority: Enum.AnimationPriority): Animation?
	local sequence = Instance.new("KeyframeSequence")
	sequence.Loop = loop
	sequence.Priority = priority
	for _, f in frames do
		keyframe(sequence, f[1] :: number, f[2] :: ArmPose)
	end
	local ok, id = pcall(function()
		return KeyframeSequenceProvider:RegisterKeyframeSequence(sequence)
	end)
	if not ok then
		warn(`[HR:Drinks] couldn't build a drink animation: {id}`)
		return nil
	end
	local animation = Instance.new("Animation")
	animation.AnimationId = id
	return animation
end

local ANIM: { [string]: Animation? } = {}

local function buildAnimations()
	ANIM.hold = register({ { 0, HOLD }, { 1, HOLD } }, true, Enum.AnimationPriority.Action)
	ANIM.chug = register({
		{ 0, HOLD },
		{ 0.3, UP },
		{ 0.55, SWALLOW },
		{ 0.8, UP },
		{ 1.05, SWALLOW },
		{ 1.3, UP },
		{ 1.55, SWALLOW },
		{ 1.8, UP },
		{ 2.15, HOLD },
	}, false, Enum.AnimationPriority.Action2)
	ANIM.toast = register({
		{ 0, HOLD },
		{ 0.35, RAISE },
		{ 1.5, RAISE },
		{ 1.9, HOLD },
	}, false, Enum.AnimationPriority.Action2)
end

-- Loaded tracks per character.
local tracks: { [Model]: { [string]: AnimationTrack } } = {}
local busy: { [Model]: boolean } = {} -- mid chug or toast
-- Where the drink sits in the hand (hand space), kept so it can be rebuilt as it empties.
local gripOffset: { [Model]: CFrame } = {}

local function trackOf(character: Model, name: string): AnimationTrack?
	local set = tracks[character]
	if set and set[name] then
		return set[name]
	end
	local animation = ANIM[name]
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if not (animation and animator and character:FindFirstChild("RightUpperArm")) then
		return nil -- R6, or the animation couldn't be built
	end
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok then
		return nil
	end
	if not set then
		set = {}
		tracks[character] = set
		character.AncestryChanged:Connect(function()
			if not character.Parent then
				tracks[character] = nil
				busy[character] = nil
				gripOffset[character] = nil
			end
		end)
	end
	set[name] = track
	return track
end

---------------------------------------------------------------- holding the drink

local function handOf(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if hand and hand:IsA("BasePart") then hand else nil
end

local function levelOf(player: Player, item): number
	local left = player:GetAttribute(SessionShop.SIPS_ATTRIBUTE)
	if type(left) ~= "number" then
		return 1
	end
	return math.clamp(left / (item.sips or 1), 0.08, 1)
end

local function build(player: Player, character: Model, item, hand: BasePart, offset: CFrame)
	local old = character:FindFirstChild(DRINK_NAME)
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = DRINK_NAME
	model:SetAttribute("ItemId", item.id)
	local base = hand.CFrame * offset
	local mouth = BUILDERS[item.id](model, base, item, levelOf(player, item))
	model.PrimaryPart = mouth
	-- Scale the whole drink up around its base.
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local rel = base:ToObjectSpace(p.CFrame)
			p.Size *= SIZE
			p.CFrame = base * (rel - rel.Position + rel.Position * SIZE)
		end
	end
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hand
			weld.Part1 = p
			weld.Parent = p
		end
	end
	model.Parent = character
end

local function removeDrink(character: Model)
	local old = character:FindFirstChild(DRINK_NAME)
	if old then
		old:Destroy()
	end
	gripOffset[character] = nil
	local set = tracks[character]
	if set then
		for _, track in set do
			track:Stop(0.3)
		end
	end
end

local function apply(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.drink))
	local old = character:FindFirstChild(DRINK_NAME)
	if old and item and old:GetAttribute("ItemId") == item.id then
		return
	end
	removeDrink(character)
	if not (item and BUILDERS[item.id]) then
		return
	end
	local hand = handOf(character)
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not (hand and rootPart) then
		return
	end
	-- Into the holding pose first, then stand the drink upright in the hand where it is.
	local hold = trackOf(character, "hold")
	if hold then
		hold:Play(0)
		task.wait(0.2)
	else
		task.wait()
	end
	if player:GetAttribute(SessionShop.ATTRIBUTE.drink) ~= item.id or not hand.Parent then
		return
	end
	local facing = rootPart.CFrame - rootPart.CFrame.Position
	-- Centred in front of the hand, facing the same way as the player (towards the room).
	local base = CFrame.new(hand.Position) * facing * CFrame.new(-0.2, -(GRIP[item.id] or 0.8) * SIZE, -0.55)
	local offset = hand.CFrame:ToObjectSpace(base)
	gripOffset[character] = offset
	build(player, character, item, hand, offset)
end

local function track(player: Player)
	player:GetAttributeChangedSignal(SessionShop.ATTRIBUTE.drink):Connect(function()
		apply(player)
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		character:WaitForChild("RightHand", 3)
		apply(player)
	end)
	if player.Character then
		task.spawn(apply, player)
	end
end

---------------------------------------------------------------- chugs and the Toast

local function popFace(head: BasePart, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(56, 56)
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.StudsOffsetWorldSpace = Vector3.new(1.2, 1.6, 0)
	gui.Adornee = head
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.Parent = gui
	gui.Parent = head
	local rise = TweenService:Create(gui, TweenInfo.new(1.4, Enum.EasingStyle.Sine), {
		StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace + Vector3.new(0, 2, 0),
	})
	TweenService:Create(label, TweenInfo.new(1.4), { TextTransparency = 1 }):Play()
	rise.Completed:Connect(function()
		gui:Destroy()
	end)
	rise:Play()
end

local function splashAt(part: BasePart, color: Color3, count: number)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE
	e.Rate = 0
	e.Color = ColorSequence.new(color)
	e.Lifetime = NumberRange.new(0.4, 0.8)
	e.Speed = NumberRange.new(2, 4)
	e.SpreadAngle = Vector2.new(60, 60)
	e.Acceleration = Vector3.new(0, -18, 0)
	e.Size = NumberSequence.new(0.14, 0.3)
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Parent = part
	e:Emit(count)
	task.delay(1.5, function()
		e:Destroy()
	end)
end

local function chug(player: Player)
	local character = player.Character
	if not character or busy[character] or not character:FindFirstChild(DRINK_NAME) then
		return
	end
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.drink))
	local anim = trackOf(character, "chug")
	busy[character] = true
	if anim then
		anim:Play(0.1)
	end
	local liquid = if item then Color3.fromHex(item.colors[1]) else Color3.new(1, 1, 1)
	-- A splash on each swallow.
	for _, t in { 0.55, 1.05, 1.55 } do
		task.delay(t, function()
			local head = character:FindFirstChild("Head")
			if head and head:IsA("BasePart") then
				splashAt(head, liquid, 8)
			end
		end)
	end
	task.delay(2.2, function()
		busy[character] = nil
		local head = character:FindFirstChild("Head")
		local left = player:GetAttribute(SessionShop.SIPS_ATTRIBUTE)
		if head and head:IsA("BasePart") then
			local face = if left == 0
				then "🥴"
				elseif item and item.id == "drink_soda" and math.random() < 0.35 then "💨"
				else "😋"
			popFace(head, face)
		end
		-- The level has dropped: rebuild the drink in the hand.
		local hand = handOf(character)
		local offset = gripOffset[character]
		if item and BUILDERS[item.id] and hand and offset and character:FindFirstChild(DRINK_NAME) then
			build(player, character, item, hand, offset)
		end
	end)
end

local function toast(player: Player)
	local character = player.Character
	if not character or busy[character] then
		return
	end
	busy[character] = true
	local anim = trackOf(character, "toast")
	if anim then
		anim:Play(0.1)
	end
	task.delay(1.9, function()
		busy[character] = nil
	end)
	-- Clink and a sparkle at the drink, once it is up.
	task.delay(0.4, function()
		local drink = character:FindFirstChild(DRINK_NAME)
		local top = drink and drink.PrimaryPart
		local at = top or character:FindFirstChild("Head")
		if not (at and at:IsA("BasePart")) then
			return
		end
		local sound = Instance.new("Sound")
		sound.SoundId = CLINK
		sound.Volume = 0.6
		sound.PlaybackSpeed = 1.8
		sound.RollOffMaxDistance = 120
		sound.Parent = at
		sound:Play()
		sound.Ended:Connect(function()
			sound:Destroy()
		end)
		local burst = Instance.new("ParticleEmitter")
		burst.Texture = SPARKLE
		burst.Rate = 0
		burst.Lifetime = NumberRange.new(0.5, 0.9)
		burst.Speed = NumberRange.new(3, 5)
		burst.SpreadAngle = Vector2.new(180, 180)
		burst.Drag = 4
		burst.Size = NumberSequence.new(0.3, 0)
		burst.Color = ColorSequence.new(Color3.fromRGB(241, 210, 122))
		burst.LightEmission = 1
		burst.Parent = at
		burst:Emit(28)
		task.delay(1.5, function()
			burst:Destroy()
		end)
	end)
end

function Drinks.start()
	buildAnimations()
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	NetClient.on("Shop_Effect", function(userId: number, itemId: string)
		local player = Players:GetPlayerByUserId(userId)
		if not player then
			return
		end
		if itemId == "sip" then
			chug(player)
		elseif itemId == "drink_toast" then
			toast(player)
		end
	end)
end

return Drinks
