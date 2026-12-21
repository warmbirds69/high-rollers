--!nonstrict
-- Chip-shop drinks (mocktails), drawn by every client:
--   * HR_Drink on a player = the glass they hold (built from parts, welded to the right
--     hand). The server clears it when the 10 minutes run out.
--   * Shop_Effect "drink_toast": the player raises their glass with a clink and sparkle.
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

local function handOf(character: Model): (BasePart?, CFrame)
	local hand = character:FindFirstChild("RightHand")
	if hand and hand:IsA("BasePart") then
		return hand, CFrame.new(0, -0.3, -0.3)
	end
	local arm = character:FindFirstChild("Right Arm") -- R6
	if arm and arm:IsA("BasePart") then
		return arm, CFrame.new(0, -1.1, -0.35)
	end
	return nil, CFrame.identity
end

local function apply(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.drink))
	local old = character:FindFirstChild(GLASS_NAME)
	if old and (not item or old:GetAttribute("ItemId") ~= item.id) then
		old:Destroy()
		old = nil
	end
	local build = item and BUILDERS[item.id]
	if not build or old then
		return
	end
	local hand, offset = handOf(character)
	if not hand then
		return
	end
	local model = Instance.new("Model")
	model.Name = GLASS_NAME
	model:SetAttribute("ItemId", item.id)
	local top = build(model, hand.CFrame * offset, item)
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

---------------------------------------------------------------- the Toast

local function shoulderOf(character: Model): (Motor6D?, CFrame)
	local upper = character:FindFirstChild("RightUpperArm")
	local joint = upper and upper:FindFirstChild("RightShoulder")
	if joint and joint:IsA("Motor6D") then
		return joint, CFrame.Angles(math.rad(105), 0, 0)
	end
	local torso = character:FindFirstChild("Torso") -- R6
	joint = torso and torso:FindFirstChild("Right Shoulder")
	if joint and joint:IsA("Motor6D") then
		return joint, CFrame.Angles(0, 0, math.rad(105))
	end
	return nil, CFrame.identity
end

local raising: { [Motor6D]: boolean } = {}

local function toast(userId: number)
	local player = Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	if not character then
		return
	end
	local joint, lift = shoulderOf(character)
	if joint and not raising[joint] then
		raising[joint] = true
		local rest = joint.C0
		local up =
			TweenService:Create(joint, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				C0 = rest * lift,
			})
		up:Play()
		task.delay(1.6, function()
			local down = TweenService:Create(joint, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { C0 = rest })
			down.Completed:Connect(function()
				raising[joint] = nil
			end)
			down:Play()
		end)
	end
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
	Players.PlayerAdded:Connect(track)
	NetClient.on("Shop_Effect", function(userId: number, itemId: string)
		if itemId == "drink_toast" then
			toast(userId)
		end
	end)
end

return Drinks
