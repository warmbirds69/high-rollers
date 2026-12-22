--!nonstrict
-- Your match chips as a real 3D stack in a ViewportFrame (green and white chips, the
-- same model as the table's chips). Each chip you earn drops in from above, lands hard
-- with a click and a little bounce, and the stack jolts. Columns of PER_COLUMN, side by
-- side; the camera backs off as the stack grows. Spent chips snap away.
--
-- Picking chips (to put on a card):
--   click the stack (no drag)    -> picks them all (the top MAX_PICK); click again clears
--   press and drag up or down    -> picks the chips you sweep, from where you pressed to
--                                   where the mouse is now
-- Picked chips float up off the stack, bob, and get a gold rim.
--
-- API: ChipStack.new(maxPick, onPick: (count) -> ()), :setCount(n), :clearPick(),
--      .picked (count), .Instance

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local ChipStacks = require(script.Parent.Parent.Parent.Controllers.ChipStacks)

local ChipStack = {}
ChipStack.__index = ChipStack

local VALUE = 25 -- green with white spots
local PER_COLUMN = 14
local STEP = 0.15 -- height per chip
local COLUMN_GAP = 0.95
local DROP_HEIGHT = 3.2
local DROP_GAP = 0.11 -- seconds between chips in one burst
local FOV = 30
local CLICK = "rbxasset://sounds/clickfast.wav"
local PURPLE = Color3.fromRGB(168, 120, 255)

local function sound(speed: number, volume: number)
	local s = Instance.new("Sound")
	s.SoundId = CLICK
	s.Volume = volume
	s.PlaybackSpeed = speed
	SoundService:PlayLocalSound(s)
end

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

-- A gold disc a little wider and thinner than the chip: shows as a rim round a picked chip.
local function addRim(piece: BasePart)
	local rim = Instance.new("Part")
	rim.Name = "Rim"
	rim.Shape = Enum.PartType.Cylinder
	rim.Size = Vector3.new(piece.Size.X * 0.7, piece.Size.Y * 1.14, piece.Size.Z * 1.14)
	rim.Color = Theme.Color.Gold
	rim.Material = Enum.Material.Neon
	rim.Anchored = false
	rim.Massless = true
	rim.CanCollide = false
	rim.CanQuery = false
	rim.CanTouch = false
	rim.CastShadow = false
	rim.CFrame = piece.CFrame
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = piece
	weld.Part1 = rim
	weld.Parent = rim
	rim.Parent = piece
end

function ChipStack.new(maxPick: number, onPick: ((number) -> ())?)
	local self = setmetatable({}, ChipStack)
	self.count = 0 -- chips drawn (or on their way)
	self.pieces = {}
	self.queue = 0
	self.maxPick = maxPick
	self.onPick = onPick
	self.lo, self.hi = 0, -1 -- picked range of piece indices (empty when hi < lo)
	self.picked = 0
	self.press = nil
	local viewport = Create("ViewportFrame", {
		Name = "Viewport",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 1, -30),
		Ambient = Color3.fromRGB(150, 150, 160),
		LightColor = Color3.fromRGB(255, 244, 220),
		LightDirection = Vector3.new(-0.4, -1, -0.6),
	})
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	self.viewport = viewport
	self.world = world
	self.camera = camera
	-- Catches presses over the whole stack.
	local hit = Create("TextButton", {
		Name = "Hit",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
	})
	self.label = Create("TextLabel", {
		Name = "Count",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, 0),
		Size = UDim2.fromOffset(0, 24),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = Color3.fromRGB(26, 20, 38),
		BackgroundTransparency = 0.1,
		TextColor3 = PURPLE,
		FontFace = Theme.Font.BodyStrong,
		TextSize = 14,
		RichText = true,
		Text = "0 chips",
		ZIndex = 4,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Create("UIStroke", { Color = PURPLE, Thickness = 1, Transparency = 0.55 }),
			Style.padding(0, 10, 0, 10),
			Create("UIScale", { Name = "Pop" }),
		},
	})
	self.Instance = Create("Frame", {
		Name = "ChipStack",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(130, 200),
		Children = { viewport, hit, self.label },
	})
	self:frame(false)

	hit.InputBegan:Connect(function(input)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		if self.count == 0 then
			return
		end
		local at = self:indexAtMouse()
		self.press = { start = at, y = self:mouse().Y, moved = false }
	end)
	UserInputService.InputChanged:Connect(function(input)
		local press = self.press
		if
			not press
			or (
				input.UserInputType ~= Enum.UserInputType.MouseMovement
				and input.UserInputType ~= Enum.UserInputType.Touch
			)
		then
			return
		end
		if not press.moved and math.abs(self:mouse().Y - press.y) > 6 then
			press.moved = true
		end
		if press.moved and press.start then
			local now = self:indexAtMouse() or press.start
			local lo, hi = math.min(press.start, now), math.max(press.start, now)
			-- At most maxPick, keeping the end the mouse is on.
			if hi - lo + 1 > self.maxPick then
				if now >= press.start then
					lo = hi - self.maxPick + 1
				else
					hi = lo + self.maxPick - 1
				end
			end
			self:setRange(lo, hi)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		local press = self.press
		if
			not press
			or (
				input.UserInputType ~= Enum.UserInputType.MouseButton1
				and input.UserInputType ~= Enum.UserInputType.Touch
			)
		then
			return
		end
		self.press = nil
		if not press.moved then
			-- A click: all of them (the top maxPick), or none if they're already picked.
			local n = #self.pieces
			local lo = math.max(1, n - self.maxPick + 1)
			if self.picked > 0 then
				self:setRange(0, -1)
			else
				self:setRange(lo, n)
			end
		end
	end)
	-- Picked chips bob.
	RunService.RenderStepped:Connect(function()
		if self.picked == 0 or not viewport:IsDescendantOf(game) then
			return
		end
		local t = os.clock()
		for i = self.lo, self.hi do
			local piece = self.pieces[i]
			if piece and not piece:GetAttribute("Dropping") then
				local lift = 0.34 + math.sin(t * 5 + i * 0.7) * 0.04
				piece.CFrame = slot(i) + Vector3.new(0, lift, 0.18)
			end
		end
	end)
	return self
end

-- The mouse in this ScreenGui's space (the HUD layer leaves room for the top bar).
function ChipStack:mouse(): Vector2
	return UserInputService:GetMouseLocation() - GuiService:GetGuiInset()
end

-- Projects a point in the stack's world onto the screen (the viewport's own camera
-- maths: vertical field of view over the frame's height).
function ChipStack:project(point: Vector3): Vector2
	local vp = self.viewport
	local size = vp.AbsoluteSize
	local p = self.camera.CFrame:PointToObjectSpace(point)
	local depth = math.max(-p.Z, 0.01)
	local f = math.tan(math.rad(FOV / 2))
	local ny = p.Y / (depth * f)
	local nx = p.X / (depth * f * (size.X / math.max(size.Y, 1)))
	return Vector2.new(
		vp.AbsolutePosition.X + (nx + 1) / 2 * size.X,
		vp.AbsolutePosition.Y + (1 - ny) / 2 * size.Y
	)
end

-- The chip nearest the mouse (nil when there are none).
function ChipStack:indexAtMouse(): number?
	local m = self:mouse()
	local best, bestD = nil, math.huge
	for i in self.pieces do
		local at = self:project(slot(i).Position)
		local d = (at - m).Magnitude
		if d < bestD then
			best, bestD = i, d
		end
	end
	return best
end

function ChipStack:setRange(lo: number, hi: number)
	if lo == self.lo and hi == self.hi then
		return
	end
	local before = self.picked
	for i, piece in self.pieces do
		local was = i >= self.lo and i <= self.hi
		local now = i >= lo and i <= hi
		if was and not now then
			local rim = piece:FindFirstChild("Rim")
			if rim then
				rim:Destroy()
			end
			TweenService:Create(
				piece,
				TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ CFrame = slot(i) }
			):Play()
		elseif now and not was then
			addRim(piece)
		end
	end
	self.lo, self.hi = lo, hi
	self.picked = math.max(0, hi - lo + 1)
	if self.picked ~= before then
		sound(if self.picked > before then 1.1 + self.picked * 0.04 else 0.85, 0.35)
	end
	self:refreshLabel()
	if self.onPick then
		self.onPick(self.picked)
	end
end

function ChipStack:clearPick()
	self:setRange(0, -1)
end

function ChipStack:refreshLabel()
	local n = self.count
	if self.picked > 0 then
		self.label.Text = `<b>{self.picked}</b> picked · {n}`
	else
		self.label.Text = `{n} chip{if n == 1 then "" else "s"}`
	end
end

-- Points the camera so every column fits.
function ChipStack:frame(animate: boolean)
	local columns = math.max(1, (math.max(self.count, 1) - 1) // PER_COLUMN + 1)
	local height = math.min(self.count, PER_COLUMN) * STEP + 0.9
	local width = (columns - 1) * COLUMN_GAP + 1
	local centre = Vector3.new((columns - 1) * COLUMN_GAP / 2, math.max(height, 1.2) / 2, 0)
	local distance = math.max(height, width * 1.4, 2.2) / (2 * math.tan(math.rad(FOV / 2))) + 1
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
	piece:SetAttribute("Dropping", true)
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
		self:refreshLabel()
		self:jolt()
		sound(0.9 + math.random() * 0.25, 0.6)
		piece.CFrame = goal + Vector3.new(0, 0.12, 0)
		local bounce = TweenService:Create(
			piece,
			TweenInfo.new(0.14, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
			{ CFrame = goal }
		)
		bounce.Completed:Connect(function()
			piece:SetAttribute("Dropping", nil)
		end)
		bounce:Play()
	end)
	fall:Play()
end

-- Shows `n` chips. More than drawn: the new ones drop in one after another (after a
-- short wait, so they land as the score shows). Fewer: the pick clears and the top
-- chips go.
function ChipStack:setCount(n: number)
	n = math.max(0, math.floor(n))
	local target = self.count + self.queue
	if n < target then
		self.queue = 0
		self:setRange(0, -1)
		while self.count > n do
			local piece = table.remove(self.pieces)
			if piece then
				piece:Destroy()
			end
			self.count -= 1
		end
		self:refreshLabel()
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
