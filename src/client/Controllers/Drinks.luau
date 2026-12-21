--!nonstrict
-- Chip-shop drinks, drawn by every client:
--   * HR_Drink on a player = the drink they hold: a giant Draft Soda Pitcher or a huge
--     bottle of Sparkling Grape Juice, built from parts and welded to the right hand.
--     The right arm bends into a holding pose (Motor6D C0, no animation upload).
--   * Shop_Effect "sip" (click any empty part of the screen while holding one): a big gulp. The arm brings
--     the drink to the mouth, the head tips back, drops fly, the drink level goes down
--     (it follows the 10 minutes left, HR_DrinkUntil) and a happy face pops up.
--   * Shop_Effect "drink_toast": the drink goes up high with a clink.
-- The server clears HR_Drink when the 10 minutes run out.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)

local Drinks = {}

local DRINK_NAME = "HR_Glass"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
-- A short built-in chime, pitched up to sound like a glass clink.
local CLINK = "rbxasset://sounds/electronicpingshort.wav"
local DURATION = 600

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

---------------------------------------------------------------- arm and head poses

type Arm = {
	shoulder: Motor6D,
	elbow: Motor6D?,
	neck: Motor6D?,
	rest: CFrame,
	elbowRest: CFrame?,
	neckRest: CFrame?,
	r6: boolean,
	tween: { Tween },
}

local arms: { [Model]: Arm } = {}
local holding: { [Model]: boolean } = {} -- characters holding a drink
local busy: { [Model]: boolean } = {} -- mid gulp or toast
-- Where the drink sits in the hand (hand space), kept so it can be rebuilt as it empties.
local gripOffset: { [Model]: CFrame } = {}

local function motor(parent: Instance?, name: string): Motor6D?
	local m = parent and parent:FindFirstChild(name)
	return if m and m:IsA("Motor6D") then m else nil
end

local function armOf(character: Model): Arm?
	local existing = arms[character]
	if existing then
		return existing
	end
	local shoulder = motor(character:FindFirstChild("RightUpperArm"), "RightShoulder")
	local arm: Arm? = nil
	if shoulder then
		local elbow = motor(character:FindFirstChild("RightLowerArm"), "RightElbow")
		local neck = motor(character:FindFirstChild("Head"), "Neck")
		arm = {
			shoulder = shoulder,
			elbow = elbow,
			neck = neck,
			rest = shoulder.C0,
			elbowRest = elbow and elbow.C0,
			neckRest = neck and neck.C0,
			r6 = false,
			tween = {},
		}
	else
		local torso = character:FindFirstChild("Torso") -- R6
		local joint = motor(torso, "Right Shoulder")
		if joint then
			local neck = motor(torso, "Neck")
			arm = {
				shoulder = joint,
				neck = neck,
				rest = joint.C0,
				neckRest = neck and neck.C0,
				r6 = true,
				tween = {},
			}
		end
	end
	if arm then
		arms[character] = arm
		character.AncestryChanged:Connect(function()
			if not character.Parent then
				arms[character] = nil
				holding[character] = nil
				busy[character] = nil
				gripOffset[character] = nil
			end
		end)
	end
	return arm
end

-- Raise the upper arm forward by `lift` degrees, bend the elbow by `bend` and tip the
-- head back by `tip`.
local function pose(
	arm: Arm,
	lift: number,
	bend: number,
	tip: number,
	seconds: number,
	style: Enum.EasingStyle?
)
	for _, t in arm.tween do
		t:Cancel()
	end
	table.clear(arm.tween)
	local info = TweenInfo.new(seconds, style or Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local function go(joint: Motor6D, goal: CFrame)
		if seconds <= 0 then
			joint.C0 = goal
		else
			local t = TweenService:Create(joint, info, { C0 = goal })
			table.insert(arm.tween, t)
			t:Play()
		end
	end
	if arm.r6 then
		go(arm.shoulder, arm.rest * CFrame.Angles(0, 0, math.rad(lift + bend * 0.5)))
		if arm.neck and arm.neckRest then
			go(arm.neck, arm.neckRest * CFrame.Angles(math.rad(-tip), 0, 0))
		end
	else
		go(arm.shoulder, arm.rest * CFrame.Angles(math.rad(lift), 0, 0))
		if arm.elbow and arm.elbowRest then
			go(arm.elbow, arm.elbowRest * CFrame.Angles(math.rad(bend), 0, 0))
		end
		if arm.neck and arm.neckRest then
			go(arm.neck, arm.neckRest * CFrame.Angles(math.rad(tip), 0, 0))
		end
	end
end

local HOLD = { lift = 30, bend = 65, tip = 0 } -- drink in front of the chest
local GULP = { lift = 75, bend = 140, tip = 28 } -- drink tipped up at the mouth
local RAISE = { lift = 150, bend = 10, tip = 8 } -- the Toast: drink held high

---------------------------------------------------------------- holding the drink

local function handOf(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if hand and hand:IsA("BasePart") then hand else nil
end

local function levelOf(player: Player): number
	local untilTime = player:GetAttribute(SessionShop.DRINK_UNTIL)
	if type(untilTime) ~= "number" then
		return 1
	end
	return math.clamp((untilTime - workspace:GetServerTimeNow()) / DURATION, 0.1, 1)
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
	local mouth = BUILDERS[item.id](model, base, item, levelOf(player))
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
	if holding[character] then
		holding[character] = nil
		local arm = armOf(character)
		if arm then
			pose(arm, 0, 0, 0, 0.4)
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
	local arm = armOf(character)
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not (hand and rootPart) then
		return
	end
	-- Bend the arm first, then stand the drink upright in the hand where it now is.
	if arm then
		pose(arm, HOLD.lift, HOLD.bend, HOLD.tip, 0)
		holding[character] = true
	end
	task.wait() -- let the joints move the hand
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

---------------------------------------------------------------- gulps and the Toast

local function popFace(head: BasePart, text: string)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(52, 52)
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
	e.Size = NumberSequence.new(0.12, 0.25)
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Parent = part
	e:Emit(count)
	task.delay(1.5, function()
		e:Destroy()
	end)
end

local function settle(character: Model, arm: Arm)
	busy[character] = nil
	if character.Parent then
		if holding[character] then
			pose(arm, HOLD.lift, HOLD.bend, HOLD.tip, 0.5)
		else
			pose(arm, 0, 0, 0, 0.5)
		end
	end
end

local function gulp(player: Player)
	local character = player.Character
	local arm = character and armOf(character)
	if not (character and arm) or busy[character] or not holding[character] then
		return
	end
	busy[character] = true
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.drink))
	local liquid = if item then Color3.fromHex(item.colors[1]) else Color3.new(1, 1, 1)
	pose(arm, GULP.lift, GULP.bend, GULP.tip, 0.4, Enum.EasingStyle.Back)
	-- Three big swallows while it's up.
	for i = 0, 2 do
		task.delay(0.45 + i * 0.35, function()
			local head = character:FindFirstChild("Head")
			if head and head:IsA("BasePart") then
				splashAt(head, liquid, 6)
			end
		end)
	end
	task.delay(1.5, function()
		local head = character:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			popFace(
				head,
				if item and item.id == "drink_soda" and math.random() < 0.35 then "💨" else "😋"
			)
		end
		settle(character, arm)
		-- The level has dropped: rebuild the drink in the hand.
		local hand = handOf(character)
		local offset = gripOffset[character]
		if item and BUILDERS[item.id] and hand and offset and holding[character] then
			build(player, character, item, hand, offset)
		end
	end)
end

local function toast(player: Player)
	local character = player.Character
	local arm = character and armOf(character)
	if not (character and arm) or busy[character] then
		return
	end
	busy[character] = true
	pose(arm, RAISE.lift, RAISE.bend, RAISE.tip, 0.45, Enum.EasingStyle.Back)
	task.delay(1.85, function()
		settle(character, arm)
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
			gulp(player)
		elseif itemId == "drink_toast" then
			toast(player)
		end
	end)
end

return Drinks
