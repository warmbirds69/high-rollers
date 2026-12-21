--!nonstrict
-- Chip-shop drinks (mocktails), drawn by every client:
--   * HR_Drink on a player = the glass they hold. The right arm bends into a holding
--     pose (Motor6D C0, no animation upload), the glass is built from parts and welded
--     to the hand, and every so often they take a sip. The server clears HR_Drink when
--     the 10 minutes run out.
--   * Shop_Effect "drink_toast": the player raises their glass high with a clink.
-- Works in rooms and the Lounge (drinks are only sold in rooms, so the Lounge has none).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)

local Drinks = {}

local GLASS_NAME = "HR_Glass"
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
-- A short built-in chime, pitched up to sound like a glass clink.
local CLINK = "rbxasset://sounds/electronicpingshort.wav"

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a Cylinder's axis is X; this stands it up
local SCALE = 1.5 -- glasses are a little larger than life so they read from the room camera

local function glassPart(
	model: Model,
	base: CFrame,
	y: number,
	height: number,
	diameter: number,
	color: Color3,
	material: Enum.Material,
	transparency: number?
)
	y, height, diameter = y * SCALE, height * SCALE, diameter * SCALE
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(height, diameter, diameter)
	p.CFrame = base * CFrame.new(0, y + height / 2, 0) * UPRIGHT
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

local GLASS = Color3.fromRGB(220, 228, 240)

local BUILDERS = {}

-- Wide shallow bowl on a stem, amber drink.
BUILDERS.drink_coupe = function(model: Model, base: CFrame, item)
	glassPart(model, base, 0, 0.04, 0.38, GLASS, Enum.Material.Glass, 0.3)
	glassPart(model, base, 0.04, 0.42, 0.06, GLASS, Enum.Material.Glass, 0.3)
	glassPart(model, base, 0.46, 0.04, 0.3, GLASS, Enum.Material.Glass, 0.3)
	glassPart(model, base, 0.5, 0.16, 0.62, GLASS, Enum.Material.Glass, 0.55)
	return glassPart(model, base, 0.52, 0.11, 0.56, Color3.fromHex(item.colors[1]), Enum.Material.Glass, 0.15)
end

-- Tall straight glass with a glowing purple drink.
BUILDERS.drink_highball = function(model: Model, base: CFrame, item)
	glassPart(model, base, 0, 0.06, 0.42, GLASS, Enum.Material.Glass, 0.3)
	glassPart(model, base, 0.06, 0.9, 0.42, GLASS, Enum.Material.Glass, 0.6)
	local drink =
		glassPart(model, base, 0.08, 0.7, 0.36, Color3.fromHex(item.colors[1]), Enum.Material.Neon, 0.2)
	local light = Instance.new("PointLight")
	light.Color = drink.Color
	light.Range = 4
	light.Brightness = 0.8
	light.Parent = drink
	return drink
end

-- Slim crystal flute with sparkles rising.
BUILDERS.drink_flute = function(model: Model, base: CFrame, item)
	glassPart(model, base, 0, 0.04, 0.34, GLASS, Enum.Material.Glass, 0.25)
	glassPart(model, base, 0.04, 0.38, 0.05, GLASS, Enum.Material.Glass, 0.25)
	glassPart(model, base, 0.42, 0.78, 0.26, GLASS, Enum.Material.Glass, 0.55)
	local drink =
		glassPart(model, base, 0.46, 0.6, 0.21, Color3.fromHex(item.colors[1]), Enum.Material.Glass, 0.1)
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Texture = SPARKLE
	bubbles.Rate = 6
	bubbles.Lifetime = NumberRange.new(0.6, 1)
	bubbles.Speed = NumberRange.new(0.4, 0.8)
	bubbles.SpreadAngle = Vector2.new(8, 8)
	bubbles.EmissionDirection = Enum.NormalId.Right -- up, on the upright cylinder
	bubbles.Size = NumberSequence.new(0.08, 0)
	bubbles.Color = ColorSequence.new(Color3.new(1, 1, 1))
	bubbles.LightEmission = 1
	bubbles.Parent = drink
	return drink
end

---------------------------------------------------------------- arm poses

-- The right arm's joints (R15: shoulder + elbow; R6: shoulder only) and their rest C0.
type Arm = {
	shoulder: Motor6D,
	elbow: Motor6D?,
	rest: CFrame,
	elbowRest: CFrame?,
	r6: boolean,
	tween: { Tween },
}

local arms: { [Model]: Arm } = {}
local holding: { [Model]: boolean } = {} -- characters holding a glass
local busy: { [Model]: boolean } = {} -- mid sip or toast

local function armOf(character: Model): Arm?
	local existing = arms[character]
	if existing then
		return existing
	end
	local upper = character:FindFirstChild("RightUpperArm")
	local shoulder = upper and upper:FindFirstChild("RightShoulder")
	local lower = character:FindFirstChild("RightLowerArm")
	local elbow = lower and lower:FindFirstChild("RightElbow")
	local arm: Arm? = nil
	if shoulder and shoulder:IsA("Motor6D") then
		arm = {
			shoulder = shoulder,
			elbow = if elbow and elbow:IsA("Motor6D") then elbow else nil,
			rest = shoulder.C0,
			elbowRest = if elbow and elbow:IsA("Motor6D") then elbow.C0 else nil,
			r6 = false,
			tween = {},
		}
	else
		local torso = character:FindFirstChild("Torso") -- R6
		local joint = torso and torso:FindFirstChild("Right Shoulder")
		if joint and joint:IsA("Motor6D") then
			arm = { shoulder = joint, rest = joint.C0, r6 = true, tween = {} }
		end
	end
	if arm then
		arms[character] = arm
		character.AncestryChanged:Connect(function()
			if not character.Parent then
				arms[character] = nil
				holding[character] = nil
				busy[character] = nil
			end
		end)
	end
	return arm
end

-- Raise the upper arm forward by `lift` degrees and bend the elbow by `bend` degrees.
local function pose(arm: Arm, lift: number, bend: number, seconds: number)
	for _, t in arm.tween do
		t:Cancel()
	end
	table.clear(arm.tween)
	local shoulderGoal = arm.rest
		* (
			if arm.r6
				then CFrame.Angles(0, 0, math.rad(lift + bend * 0.5))
				else CFrame.Angles(math.rad(lift), 0, 0)
		)
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	local function go(joint: Motor6D, goal: CFrame)
		if seconds <= 0 then
			joint.C0 = goal
		else
			local t = TweenService:Create(joint, info, { C0 = goal })
			table.insert(arm.tween, t)
			t:Play()
		end
	end
	go(arm.shoulder, shoulderGoal)
	if arm.elbow and arm.elbowRest then
		go(arm.elbow, arm.elbowRest * CFrame.Angles(math.rad(bend), 0, 0))
	end
end

local HOLD = { lift = 35, bend = 70 } -- glass in front of the chest
local SIP = { lift = 55, bend = 125 } -- glass at the mouth
local RAISE = { lift = 150, bend = 10 } -- the Toast: glass held high

---------------------------------------------------------------- the glass

local function handOf(character: Model): BasePart?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	return if hand and hand:IsA("BasePart") then hand else nil
end

local function removeGlass(character: Model)
	local old = character:FindFirstChild(GLASS_NAME)
	if old then
		old:Destroy()
	end
	if holding[character] then
		holding[character] = nil
		local arm = armOf(character)
		if arm then
			pose(arm, 0, 0, 0.4)
		end
	end
end

local function apply(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.drink))
	local old = character:FindFirstChild(GLASS_NAME)
	if old and item and old:GetAttribute("ItemId") == item.id then
		return
	end
	removeGlass(character)
	local build = item and BUILDERS[item.id]
	if not build then
		return
	end
	local hand = handOf(character)
	local arm = armOf(character)
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if not (hand and rootPart) then
		return
	end
	-- Bend the arm first, then build the glass upright in the hand where it now is.
	if arm then
		pose(arm, HOLD.lift, HOLD.bend, 0)
		holding[character] = true
	end
	task.wait() -- let the joints move the hand
	if player:GetAttribute(SessionShop.ATTRIBUTE.drink) ~= item.id or not hand.Parent then
		return
	end
	local facing = rootPart.CFrame - rootPart.CFrame.Position
	local base = CFrame.new(hand.Position) * facing * CFrame.new(0, -0.35 * SCALE, -0.1)
	local model = Instance.new("Model")
	model.Name = GLASS_NAME
	model:SetAttribute("ItemId", item.id)
	local top = build(model, base, item)
	model.PrimaryPart = top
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

---------------------------------------------------------------- sips and the Toast

local function gesture(character: Model, target, hold: number)
	local arm = armOf(character)
	if not arm or busy[character] then
		return
	end
	busy[character] = true
	pose(arm, target.lift, target.bend, 0.45)
	task.delay(0.45 + hold, function()
		busy[character] = nil
		if character.Parent then
			if holding[character] then
				pose(arm, HOLD.lift, HOLD.bend, 0.5)
			else
				pose(arm, 0, 0, 0.5)
			end
		end
	end)
end

local function toast(userId: number)
	local player = Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	if not character then
		return
	end
	gesture(character, RAISE, 1.4)
	-- Clink and a little sparkle at the glass, once the glass is up.
	task.delay(0.35, function()
		local glass = character:FindFirstChild(GLASS_NAME)
		local top = glass and glass.PrimaryPart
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
		burst.Size = NumberSequence.new(0.25, 0)
		burst.Color = ColorSequence.new(Color3.fromRGB(241, 210, 122))
		burst.LightEmission = 1
		burst.Parent = at
		burst:Emit(24)
		task.delay(1.5, function()
			burst:Destroy()
		end)
	end)
end

function Drinks.start()
	for _, player in Players:GetPlayers() do
		track(player)
	end
	-- Every so often, everyone holding a glass takes a sip (each at their own moment).
	task.spawn(function()
		while true do
			task.wait(1)
			for character in holding do
				if not busy[character] and math.random() < 0.09 then
					gesture(character, SIP, 1.1)
				end
			end
		end
	end)
	Players.PlayerAdded:Connect(track)
	NetClient.on("Shop_Effect", function(userId: number, itemId: string)
		if itemId == "drink_toast" then
			toast(userId)
		end
	end)
end

return Drinks
