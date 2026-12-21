--!strict
-- HIGH ROLLERS loading screen (ReplicatedFirst, so it shows before anything else).
-- Replaces Roblox's default loading screen when you first join the Lounge or a room,
-- and is handed to TeleportService so the same screen covers the teleport between
-- places. It fades out once the game has loaded, the HIGH ROLLERS UI is up and your
-- avatar is in, and stays at least MIN_SHOW seconds so it never just flashes.
--
-- LOGO_IMAGE: the logo's Roblox image id (Creator Hub > Development Items > Images).
-- With no id yet (0) the screen shows the name in the same gold and purple instead.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")

local LOGO_IMAGE = 95433695121875 -- HIGH ROLLERS logo (uploaded by ayds)
local LOGO_ASPECT = 1536 / 1024
local MIN_SHOW = 2.5
local MAX_WAIT = 20

local BG = Color3.fromRGB(11, 11, 14)
local GOLD = Color3.fromRGB(212, 175, 55)
local GOLD_SOFT = Color3.fromRGB(241, 210, 122)
local PURPLE = Color3.fromRGB(123, 79, 224)
local MUTED = Color3.fromRGB(170, 164, 182)

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function make(className: string, props: { [string]: any }, parent: Instance?): any
	local instance = Instance.new(className)
	for key, value in props do
		(instance :: any)[key] = value
	end
	if parent then
		instance.Parent = parent
	end
	return instance
end

local function build(): ScreenGui
	local gui = make("ScreenGui", {
		Name = "HR_Loading",
		DisplayOrder = 1000,
		IgnoreGuiInset = true,
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.None,
	})
	local bg = make("Frame", {
		Name = "Background",
		BackgroundColor3 = BG,
		Size = UDim2.fromScale(1, 1),
		BorderSizePixel = 0,
	}, gui)
	-- A soft purple glow behind the logo.
	local glow = make("Frame", {
		Name = "Glow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromScale(1.1, 1.1),
		BackgroundColor3 = PURPLE,
		BorderSizePixel = 0,
	}, bg)
	make("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55),
			NumberSequenceKeypoint.new(0.6, 0.9),
			NumberSequenceKeypoint.new(1, 1),
		}),
	}, glow)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, glow)

	local holder = make("Frame", {
		Name = "Logo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromScale(0.5, 0.5),
		BackgroundTransparency = 1,
	}, bg)
	make("UIAspectRatioConstraint", { AspectRatio = LOGO_ASPECT }, holder)
	make("UISizeConstraint", { MaxSize = Vector2.new(720, 480) }, holder)
	if LOGO_IMAGE ~= 0 then
		make("ImageLabel", {
			Name = "Image",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Image = `rbxassetid://{LOGO_IMAGE}`,
			ScaleType = Enum.ScaleType.Fit,
		}, holder)
	else
		local function word(text: string, color: Color3, y: number)
			local label = make("TextLabel", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, y),
				Size = UDim2.fromScale(1, 0.38),
				Text = text,
				TextScaled = true,
				TextColor3 = color,
				FontFace = Font.fromName("Montserrat", Enum.FontWeight.Heavy),
			}, holder)
			make("UIStroke", { Color = Color3.fromRGB(24, 14, 34), Thickness = 4 }, label)
		end
		word("HIGH", GOLD_SOFT, 0.3)
		word("ROLLERS", PURPLE, 0.68)
	end

	make("TextLabel", {
		Name = "Status",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.78, 0),
		Size = UDim2.fromOffset(400, 24),
		-- The Lounge place id (Config/Places isn't loaded yet this early).
		Text = if game.PlaceId == 99768552237245 then "Opening the club..." else "Taking your seat...",
		TextSize = 18,
		TextColor3 = MUTED,
		FontFace = Font.fromName("Montserrat", Enum.FontWeight.SemiBold),
	}, bg)
	-- Three chips that pulse in turn.
	local dots = make("Frame", {
		Name = "Chips",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.78, 34),
		Size = UDim2.fromOffset(96, 20),
	}, bg)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 12),
	}, dots)
	for i = 1, 3 do
		local chip = make("Frame", {
			Name = `Chip{i}`,
			Size = UDim2.fromOffset(16, 16),
			BackgroundColor3 = if i == 2 then PURPLE else GOLD,
			LayoutOrder = i,
		}, dots)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, chip)
		make("UIStroke", { Color = GOLD_SOFT, Thickness = 2 }, chip)
	end
	return gui
end

-- The arriving teleport's screen if there is one (same look), otherwise a new one.
local arriving = TeleportService:GetArrivingTeleportGui()
local gui: ScreenGui = if arriving
		and arriving:IsA("ScreenGui")
		and arriving.Name == "HR_Loading"
	then arriving
	else build()
gui.Parent = playerGui
ReplicatedFirst:RemoveDefaultLoadingScreen()

-- Teleports from here show the same screen.
pcall(function()
	TeleportService:SetTeleportGui(build())
end)

local background = gui:WaitForChild("Background") :: Frame
local logo = background:WaitForChild("Logo") :: Frame
local chips = background:WaitForChild("Chips") :: Frame
local shownAt = os.clock()
local done = false

-- Gentle logo float and chip pulse until we fade.
task.spawn(function()
	local t = 0
	while not done do
		t += task.wait()
		logo.Position = UDim2.fromScale(0.5, 0.45 + math.sin(t * 1.6) * 0.008)
		logo.Rotation = math.sin(t * 0.9) * 1.2
		for i = 1, 3 do
			local chip = chips:FindFirstChild(`Chip{i}`) :: Frame?
			if chip then
				local s = 16 + 6 * math.max(0, math.sin(t * 4 - i * 0.9))
				chip.Size = UDim2.fromOffset(s, s)
			end
		end
	end
end)

if LOGO_IMAGE ~= 0 then
	local image = logo:FindFirstChild("Image")
	if image then
		task.spawn(function()
			pcall(ContentProvider.PreloadAsync, ContentProvider, { image })
		end)
	end
end

-- Wait for the game, the HIGH ROLLERS UI and the avatar (each with a time limit).
if not game:IsLoaded() then
	game.Loaded:Wait()
end
local deadline = os.clock() + MAX_WAIT
local function waitFor(check: () -> boolean)
	while not check() and os.clock() < deadline do
		task.wait(0.1)
	end
end
waitFor(function()
	return playerGui:FindFirstChild("HR_TopBar") ~= nil
end)
waitFor(function()
	local character = player.Character
	return character ~= nil and character:FindFirstChild("HumanoidRootPart") ~= nil
end)
local left = MIN_SHOW - (os.clock() - shownAt)
if left > 0 then
	task.wait(left)
end

-- Fade everything out, then remove the screen.
local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
for _, item in gui:GetDescendants() do
	if item:IsA("Frame") then
		TweenService:Create(item, info, { BackgroundTransparency = 1 }):Play()
	elseif item:IsA("TextLabel") then
		TweenService:Create(item, info, { TextTransparency = 1 }):Play()
	elseif item:IsA("ImageLabel") then
		TweenService:Create(item, info, { ImageTransparency = 1 }):Play()
	elseif item:IsA("UIStroke") then
		TweenService:Create(item, info, { Transparency = 1 }):Play()
	end
end
task.wait(0.65)
done = true
gui:Destroy()
