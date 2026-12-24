--!strict
-- HIGH ROLLERS loading screen (ReplicatedFirst, so it shows before anything else).
-- The world heavily blurred, with only the logo floating slowly over it. Replaces Roblox's
-- default loading screen when you join the Lounge or a room, and is handed to
-- TeleportService so the same screen covers teleports between places. It stays at
-- least MIN_SHOW seconds and until the game, the HIGH ROLLERS UI and your avatar are
-- in, then fades out while the world un-blurs behind it.
--
-- LOGO_ID: the logo's Roblox id. An Image id is used directly. If it doesn't load
-- (for example it is a Decal id) the asset thumbnail is used instead, which works
-- for both.

local Players = game:GetService("Players")
local ReplicatedFirst = game:GetService("ReplicatedFirst")
local TeleportService = game:GetService("TeleportService")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")

local LOGO_ID = 128544663756858 -- HIGH ROLLERS logo (uploaded by ayds)
local LOGO_ASPECT = 1536 / 1024
local MIN_SHOW = 6
local MAX_WAIT = 25
local FADE = 1.2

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
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, gui)
	local holder = make("Frame", {
		Name = "Logo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.55, 0.55),
		BackgroundTransparency = 1,
		ZIndex = 3,
	}, bg)
	make("UIAspectRatioConstraint", { AspectRatio = LOGO_ASPECT }, holder)
	make("UISizeConstraint", { MaxSize = Vector2.new(780, 520) }, holder)
	make("ImageLabel", {
		Name = "Image",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = `rbxassetid://{LOGO_ID}`,
		ScaleType = Enum.ScaleType.Fit,
		ZIndex = 3,
	}, holder)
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

pcall(function()
	TeleportService:SetTeleportGui(build())
end)

-- The background is the world itself, heavily blurred; it sharpens as the logo fades.
local blur = make("BlurEffect", { Name = "HR_LoadingBlur", Size = 56 }, Lighting)

local background = gui:WaitForChild("Background") :: Frame
local logo = background:WaitForChild("Logo") :: Frame
local image = logo:WaitForChild("Image") :: ImageLabel
local shownAt = os.clock()
local done = false

-- Load the logo; fall back to the asset thumbnail if the id isn't a plain image.
task.spawn(function()
	local ok = false
	pcall(function()
		ContentProvider:PreloadAsync({ image }, function(_, status)
			ok = status == Enum.AssetFetchStatus.Success
		end)
	end)
	if not ok or not image.IsLoaded then
		image.Image = `rbxthumb://type=Asset&id={LOGO_ID}&w=768&h=432`
	end
end)

-- Keep the HIGH ROLLERS UI hidden until the fade, so only the blurred world and the
-- logo show (a blur effect doesn't blur 2D UI).
local hidden: { ScreenGui } = {}
local function hide(child: Instance)
	if child:IsA("ScreenGui") and child ~= gui and child.Enabled then
		child.Enabled = false
		table.insert(hidden, child)
	end
end
for _, child in playerGui:GetChildren() do
	hide(child)
end
local hiding = playerGui.ChildAdded:Connect(hide)

-- Slow float for the logo.
task.spawn(function()
	local t = 0
	while not done do
		t += task.wait()
		logo.Position = UDim2.fromScale(0.5, 0.5 + math.sin(t * 0.8) * 0.015)
		logo.Rotation = math.sin(t * 0.5) * 1.5
	end
end)

-- Wait for the game, the HIGH ROLLERS UI and the avatar or the menu (each with a time limit).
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
	if playerGui:FindFirstChild("HR_Menu") then
		return true -- the menu screen: nobody has an avatar there
	end
	local character = player.Character
	return character ~= nil and character:FindFirstChild("HumanoidRootPart") ~= nil
end)
local left = MIN_SHOW - (os.clock() - shownAt)
if left > 0 then
	task.wait(left)
end

-- Fade everything out and un-blur the world, then clean up.
local info = TweenInfo.new(FADE, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
hiding:Disconnect()
for _, screen in hidden do
	screen.Enabled = true
end
TweenService:Create(blur, info, { Size = 0 }):Play()
for _, item in gui:GetDescendants() do
	if item:IsA("Frame") then
		TweenService:Create(item, info, { BackgroundTransparency = 1 }):Play()
	elseif item:IsA("ImageLabel") then
		TweenService:Create(item, info, { ImageTransparency = 1 }):Play()
	elseif item:IsA("UIGradient") then
		-- Gradient frames fade through BackgroundTransparency above.
		continue
	end
end
task.wait(FADE + 0.05)
done = true
blur:Destroy()
gui:Destroy()
