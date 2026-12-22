--!nonstrict
-- Your match chips as a real 3D stack in a ViewportFrame (green and white chips, the
-- same model as the table's chips). Each chip you earn drops in from above, lands hard
-- with a click and a little bounce, and the stack jolts. Columns of PER_COLUMN, side by
-- side; the camera backs off as the stack grows. Decreases snap (spent, new match).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local ChipStacks = require(script.Parent.Parent.Parent.Controllers.ChipStacks)

local ChipStack = {}
ChipStack.__index = ChipStack

local VALUE = 25 -- green with white spots
local PER_COLUMN = 12
local STEP = 0.15 -- height per chip
local COLUMN_GAP = 0.95
local DROP_HEIGHT = 3.2
local DROP_GAP = 0.11 -- seconds between chips in one burst
local CLICK = "rbxasset://sounds/clickfast.wav"

local function slot(i: number): CFrame
	local column = (i - 1) // PER_COLUMN
	local level = (i - 1) % PER_COLUMN
	-- A little jitter so it reads as a hand-made stack, the same every time.
	local jx = math.sin(i * 12.9898) * 0.03
	local jz = math.cos(i * 78.233) * 0.03
	return CFrame.new(column * COLUMN_GAP + jx, 0.07 + level * STEP, jz)
		* CFrame.Angles(0, i * 0.7, 0)
		* CFrame.Angles(0, 0, math.rad(90))
end

function ChipStack.new()
	local self = setmetatable({}, ChipStack)
	self.count = 0 -- chips drawn (or on their way)
	self.pieces = {}
	self.queue = 0
	self.lifted = 0
	local viewport = Create("ViewportFrame", {
		Name = "Viewport",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Ambient = Color3.fromRGB(150, 150, 160),
		LightColor = Color3.fromRGB(255, 244, 220),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
	})
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	self.world = world
	self.camera = camera
	self.label = Create("TextLabel", {
		Name = "Count",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.fromOffset(120, 24),
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.15,
		TextColor3 = Theme.Color.GoldSoft,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 15,
		Text = "0 chips",
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.stroke(Theme.Color.Gold, 1, 0.5),
			Create("UIScale", { Name = "Pop" }),
		},
	})
	self.Instance = Create("Frame", {
		Name = "ChipStack",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(140, 220),
		Children = { viewport, self.label },
	})
	self:frame(false)
	return self
end

-- Points the camera so every column fits.
function ChipStack:frame(animate: boolean)
	local columns = math.max(1, (math.max(self.count, 1) - 1) // PER_COLUMN + 1)
	local height = math.min(self.count, PER_COLUMN) * STEP + 0.6
	local width = (columns - 1) * COLUMN_GAP + 1
	local centre = Vector3.new((columns - 1) * COLUMN_GAP / 2, math.max(height, 1.2) / 2, 0)
	local distance = math.max(height, width * 1.4, 2.2) / (2 * math.tan(math.rad(15))) + 1
	local goal = CFrame.lookAt(centre + Vector3.new(0, distance * 0.35, distance), centre)
	if animate then
		TweenService:Create(self.camera, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { CFrame = goal }):Play()
	else
		self.camera.CFrame = goal
	end
	self.home = goal
end

function ChipStack:jolt()
	local home = self.home
	self.camera.CFrame = home * CFrame.new(0, -0.08, 0) * CFrame.Angles(math.rad(1.2), 0, math.rad(0.8))
	TweenService:Create(
		self.camera,
		TweenInfo.new(0.22, Enum.EasingStyle.Elastic, Enum.EasingDirection.Out),
		{ CFrame = home }
	):Play()
	local pop = self.label:FindFirstChild("Pop")
	pop.Scale = 1.35
	TweenService
		:Create(pop, TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 })
		:Play()
end

function ChipStack:dropOne()
	self.count += 1
	local i = self.count
	local piece = ChipStacks.newPiece(VALUE)
	piece.CanQuery = false
	local goal = slot(i)
	piece.CFrame = goal + Vector3.new(0, DROP_HEIGHT, 0)
	piece.Parent = self.world
	table.insert(self.pieces, piece)
	self:frame(true)
	-- Fall fast, land hard, small bounce.
	local fall = TweenService:Create(
		piece,
		TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ CFrame = goal }
	)
	fall.Completed:Connect(function()
		if not piece.Parent then
			return
		end
		self.label.Text = `{self.count} chip{if self.count == 1 then "" else "s"}`
		self:jolt()
		local click = Instance.new("Sound")
		click.SoundId = CLICK
		click.Volume = 0.6
		click.PlaybackSpeed = 0.9 + math.random() * 0.25
		SoundService:PlayLocalSound(click)
		piece.CFrame = goal + Vector3.new(0, 0.12, 0)
		TweenService:Create(
			piece,
			TweenInfo.new(0.14, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
			{ CFrame = goal }
		):Play()
	end)
	fall:Play()
end

-- Lifts the top `n` chips off the stack (0 puts them all back): for dragging chips
-- onto a card.
function ChipStack:lift(n: number)
	n = math.clamp(n, 0, #self.pieces)
	if n == self.lifted then
		return
	end
	self.lifted = n
	local total = #self.pieces
	for i, piece in self.pieces do
		local up = i > total - n
		local goal = slot(i)
			+ (if up then Vector3.new(0, 0.7 + (i - (total - n)) * 0.05, 0.35) else Vector3.zero)
		TweenService:Create(
			piece,
			TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ CFrame = goal }
		):Play()
	end
	if n > 0 then
		local tick = Instance.new("Sound")
		tick.SoundId = CLICK
		tick.Volume = 0.35
		tick.PlaybackSpeed = 1.2 + n * 0.05
		SoundService:PlayLocalSound(tick)
	end
end

-- Shows `n` chips. More than drawn: the new ones drop in one after another (after a
-- short wait, so they land as the score shows). Fewer: snaps down.
function ChipStack:setCount(n: number)
	n = math.max(0, math.floor(n))
	local target = self.count + self.queue
	if n < target then
		self.queue = 0
		self.lifted = 0
		while self.count > n do
			local piece = table.remove(self.pieces)
			if piece then
				piece:Destroy()
			end
			self.count -= 1
		end
		self.label.Text = `{self.count} chip{if self.count == 1 then "" else "s"}`
		self:frame(true)
		return
	end
	local extra = n - target
	if extra <= 0 then
		return
	end
	self.queue += extra
	task.delay(0.45, function()
		for _ = 1, extra do
			if self.queue <= 0 then
				return
			end
			self.queue -= 1
			self:dropOne()
			task.wait(math.max(0.04, DROP_GAP - self.queue * 0.006))
		end
	end)
end

return ChipStack
