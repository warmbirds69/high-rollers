--!nonstrict
-- Draws chip-shop items on everyone, the same on every screen:
--   * Nameplates: a glowing name tag above the head (Player attribute HR_Nameplate).
--   * Reactions: one-off bursts when the server sends Shop_Effect (userId, itemId).
-- Auras belong to the seat: see SeatAuras (rooms only).
-- Works in rooms and in the Lounge (keepsakes are worn everywhere). Particles use
-- Roblox's built-in textures, so nothing has to be uploaded.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)

local ShopEffects = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local function hex(item, i: number?): Color3
	local value = item.colors[i or 1] or item.colors[1]
	return if value then Color3.fromHex(value) else Color3.new(1, 1, 1)
end

---------------------------------------------------------------- nameplates

local shimmering: { [UIGradient]: boolean } = {}
local pulsing: { [TextLabel]: boolean } = {}

-- VIP: a gold badge with a slow shine, in front of the name on every nameplate a VIP wears.
local VIP_PLATE = "nameplate_vip"

local function showsBadge(player: Player, item): boolean
	return item.id == VIP_PLATE or player:GetAttribute("HR_VIP") == true
end

local function vipBadge(): Frame
	local gold = hex(SessionShop.get(VIP_PLATE))
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.Size = UDim2.fromOffset(46, 24)
	badge.BackgroundColor3 = Color3.new(1, 1, 1)
	badge.LayoutOrder = 1
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 7)
	corner.Parent = badge
	local edge = Instance.new("UIStroke")
	edge.Color = Color3.fromRGB(38, 26, 8)
	edge.Thickness = 2
	edge.Parent = badge
	local shine = Instance.new("UIGradient")
	shine.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, gold),
		ColorSequenceKeypoint.new(0.42, gold),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 248, 220)),
		ColorSequenceKeypoint.new(0.58, gold),
		ColorSequenceKeypoint.new(1, gold),
	})
	shine.Rotation = 20
	shine.Parent = badge
	shimmering[shine] = true
	shine.Destroying:Connect(function()
		shimmering[shine] = nil
	end)
	local text = Instance.new("TextLabel")
	text.BackgroundTransparency = 1
	text.Size = UDim2.fromScale(1, 1)
	text.FontFace = Theme.Font.Title
	text.TextSize = 17
	text.Text = "VIP"
	text.TextColor3 = Color3.fromRGB(38, 26, 8)
	text.Parent = badge
	return badge
end

local function buildNameplate(player: Player, item): BillboardGui
	local gui = Instance.new("BillboardGui")
	gui.Name = "HR_Nameplate"
	gui.Size = UDim2.fromOffset(220, 34)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 1.55, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 90
	gui.ResetOnSpawn = false

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.FontFace = Theme.Font.Title
	label.TextSize = 22
	label.Text = player.DisplayName
	label.TextColor3 = hex(item)
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.35
	label.Parent = gui

	local glow = Instance.new("UIStroke")
	glow.Color = hex(item)
	glow.Thickness = 1.5
	glow.Transparency = 0.45
	glow.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	glow.Parent = label

	if #item.colors >= 2 and item.id ~= VIP_PLATE then -- the VIP name stays plain gold
		label.TextColor3 = Color3.new(1, 1, 1)
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, hex(item, 1)),
			ColorSequenceKeypoint.new(0.5, hex(item, 2)),
			ColorSequenceKeypoint.new(1, hex(item, 1)),
		})
		gradient.Parent = label
		shimmering[gradient] = true
		gradient.Destroying:Connect(function()
			shimmering[gradient] = nil
		end)
	end
	if item.id == "nameplate_neon" then
		pulsing[label] = true
		label.Destroying:Connect(function()
			pulsing[label] = nil
		end)
	end
	if showsBadge(player, item) then
		gui.Size = UDim2.fromOffset(300, 34)
		label.Size = UDim2.fromScale(0, 1)
		label.AutomaticSize = Enum.AutomaticSize.X
		label.LayoutOrder = 2
		vipBadge().Parent = gui
		local row = Instance.new("UIListLayout")
		row.FillDirection = Enum.FillDirection.Horizontal
		row.HorizontalAlignment = Enum.HorizontalAlignment.Center
		row.VerticalAlignment = Enum.VerticalAlignment.Center
		row.SortOrder = Enum.SortOrder.LayoutOrder
		row.Padding = UDim.new(0, 7)
		row.Parent = gui
	end
	return gui
end

---------------------------------------------------------------- particles

local function emitter(props): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = "HR_Reaction"
	e.LightEmission = 1
	e.LightInfluence = 0
	e.SpreadAngle = Vector2.new(180, 180)
	for key, value in props do
		e[key] = value
	end
	return e
end

---------------------------------------------------------------- applying worn items

local function apply(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local head = character:FindFirstChild("Head")

	local plate = SessionShop.get(player:GetAttribute("HR_Nameplate"))
	local oldPlate = head and head:FindFirstChild("HR_Nameplate")
	local badge = plate ~= nil and showsBadge(player, plate)
	if
		oldPlate
		and (
			not plate
			or oldPlate:GetAttribute("ItemId") ~= plate.id
			or oldPlate:GetAttribute("Badge") ~= badge
		)
	then
		oldPlate:Destroy()
		oldPlate = nil
	end
	if plate and head and not oldPlate then
		local gui = buildNameplate(player, plate)
		gui:SetAttribute("ItemId", plate.id)
		gui:SetAttribute("Badge", badge)
		gui.Adornee = head
		gui.Parent = head
	end
end

local function track(player: Player)
	for _, name in { "HR_Nameplate", "HR_VIP" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			apply(player)
		end)
	end
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		apply(player)
	end)
	if player.Character then
		task.spawn(apply, player)
	end
end

---------------------------------------------------------------- reactions

local function anchorAbove(player: Player): BasePart?
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head else nil
end

local function confetti(head: BasePart, item)
	local origin = head.Position + Vector3.new(0, 3, 0)
	for i = 1, 36 do
		local bit = Instance.new("Part")
		bit.Size = Vector3.new(0.18, 0.02, 0.28)
		bit.Color = hex(item, (i % #item.colors) + 1)
		bit.Material = Enum.Material.SmoothPlastic
		bit.Anchored = true
		bit.CanCollide = false
		bit.CanQuery = false
		bit.CanTouch = false
		bit.CastShadow = false
		bit.CFrame = CFrame.new(origin)
		bit.Parent = workspace
		local spread =
			Vector3.new(math.random(-30, 30) / 10, math.random(5, 25) / 10, math.random(-30, 30) / 10)
		local fall = origin + spread - Vector3.new(0, 4.5 + math.random() * 2, 0)
		local spin = CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6)
		local up = TweenService:Create(
			bit,
			TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = CFrame.new(origin + spread) * spin }
		)
		up.Completed:Connect(function()
			local down = TweenService:Create(
				bit,
				TweenInfo.new(1.6 + math.random() * 0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
				{ CFrame = CFrame.new(fall) * spin * CFrame.Angles(2, 3, 1), Transparency = 1 }
			)
			down.Completed:Connect(function()
				bit:Destroy()
			end)
			down:Play()
		end)
		up:Play()
	end
end

local function floaters(head: BasePart, symbol: string, color: Color3)
	for i = 1, 7 do
		task.delay(i * 0.12, function()
			if not head.Parent then
				return
			end
			local gui = Instance.new("BillboardGui")
			gui.Size = UDim2.fromOffset(44, 44)
			gui.LightInfluence = 0
			gui.AlwaysOnTop = false
			gui.MaxDistance = 90
			gui.StudsOffsetWorldSpace =
				Vector3.new((math.random() - 0.5) * 2.4, 1.8, (math.random() - 0.5) * 1)
			gui.Adornee = head
			local label = Instance.new("TextLabel")
			label.BackgroundTransparency = 1
			label.Size = UDim2.fromScale(1, 1)
			label.Text = symbol
			label.TextScaled = true
			label.TextColor3 = color
			label.Parent = gui
			gui.Parent = head
			local rise = TweenService:Create(gui, TweenInfo.new(1.8, Enum.EasingStyle.Sine), {
				StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace + Vector3.new(0, 3.2, 0),
			})
			TweenService:Create(label, TweenInfo.new(1.8), { TextTransparency = 1 }):Play()
			rise.Completed:Connect(function()
				gui:Destroy()
			end)
			rise:Play()
		end)
	end
end

local function sparkBurst(head: BasePart, color: Color3)
	local e = emitter({
		Texture = SPARKLE,
		Color = ColorSequence.new(color),
		Rate = 0,
		Lifetime = NumberRange.new(0.8, 1.3),
		Speed = NumberRange.new(4, 7),
		Drag = 3,
		Acceleration = Vector3.new(0, 2, 0),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }),
	})
	e.Name = "HR_Spark"
	e.Parent = head
	e:Emit(40)
	task.delay(2, function()
		e:Destroy()
	end)
end

-- Green splash falling in front of the face (the Throw Up emote).
local function splash(head: BasePart, color: Color3)
	local at = Instance.new("Attachment")
	at.Position = Vector3.new(0, -0.3, -0.7)
	at.Parent = head
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE
	e.Rate = 0
	e.Color = ColorSequence.new(color, color:Lerp(Color3.new(0.3, 0.5, 0.1), 0.5))
	e.Lifetime = NumberRange.new(0.6, 1)
	e.Speed = NumberRange.new(4, 7)
	e.SpreadAngle = Vector2.new(18, 18)
	e.EmissionDirection = Enum.NormalId.Front
	e.Acceleration = Vector3.new(0, -30, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 0.6) })
	e.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.Parent = at
	for i = 0, 3 do
		task.delay(i * 0.18, function()
			e:Emit(14)
		end)
	end
	task.delay(2.5, function()
		at:Destroy()
	end)
end

local function playReaction(userId: number, itemId: string)
	local item = SessionShop.get(itemId)
	local player = Players:GetPlayerByUserId(userId)
	local head = player and anchorAbove(player)
	if not item or not head then
		return
	end
	if item.id == "reaction_confetti" then
		confetti(head, item)
	elseif item.id == "reaction_applause" then
		floaters(head, "👏", Color3.new(1, 1, 1))
		sparkBurst(head, hex(item))
	elseif item.id == "reaction_hearts" then
		floaters(head, "❤", hex(item))
	elseif item.id == "reaction_sick" then
		floaters(head, "🤮", Color3.new(1, 1, 1))
		splash(head, hex(item))
	elseif item.symbol then
		floaters(head, item.symbol, Color3.new(1, 1, 1))
		sparkBurst(head, hex(item))
	end
end

function ShopEffects.start()
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	NetClient.on("Shop_Effect", playReaction)

	-- Shimmer and pulse, shared by every nameplate.
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local offset = (now * 0.4) % 2 - 1
		for gradient in shimmering do
			gradient.Offset = Vector2.new(offset, 0)
		end
		local glow = 0.15 + 0.25 * (0.5 + 0.5 * math.sin(now * 3))
		for label in pulsing do
			label.TextStrokeTransparency = glow
			local stroke = label:FindFirstChildWhichIsA("UIStroke")
			if stroke then
				stroke.Transparency = glow + 0.2
			end
		end
	end)
end

return ShopEffects
