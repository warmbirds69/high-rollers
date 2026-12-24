--!strict
-- The Stop the Ball wheel in the 3D room: one model (Shared/Models/BallWheel) scaled to
-- whatever table it is put on, plus its balls, target light and brake line. It only draws;
-- StopTheBallTable tells it what to show.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local StopTheBall = require(ReplicatedStorage.Shared.Games.StopTheBall)
local Create = require(script.Parent.Parent.UI.Core.Create)
local ChipStacks = require(script.Parent.ChipStacks)
local TableSpot = require(script.Parent.TableSpot)

local BallWheel = {}

local W = StopTheBall.WHEEL
local BULB_ON = Color3.fromRGB(255, 214, 140)
local BULB_OFF = Color3.fromRGB(92, 62, 40)

-- Ball colours by player number.
BallWheel.COLORS = table.freeze({
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(255, 93, 115),
	Color3.fromRGB(53, 208, 255),
	Color3.fromRGB(255, 154, 61),
	Color3.fromRGB(102, 224, 138),
	Color3.fromRGB(197, 139, 255),
	Color3.fromRGB(255, 127, 209),
	Color3.fromRGB(91, 140, 255),
	Color3.fromRGB(214, 238, 82),
})

export type Rig = {
	Model: Model,
	scale: number,
	home: CFrame,
	pose: (self: Rig, at: CFrame, size: number) -> (),
	point: (self: Rig, angle: number, radius: number, height: number) -> Vector3,
	setBall: (self: Rig, index: number, position: Vector3?) -> Part,
	setTrail: (self: Rig, index: number, on: boolean) -> (),
	dropBalls: (self: Rig) -> (),
	setMine: (self: Rig, index: number?) -> (),
	setTarget: (self: Rig, angle: number?) -> (),
	setBrakeLine: (self: Rig, angle: number?) -> (),
	setLights: (self: Rig, on: boolean, clock: number, speed: number) -> (),
	setPrize: (self: Rig, count: number) -> { BasePart },
	destroy: (self: Rig) -> (),
}

local function plain(props: { [string]: any }): Part
	local base: { [string]: any } = {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}
	for key, value in props do
		base[key] = value
	end
	return Create("Part", base)
end

function BallWheel.new(parent: Instance, spot: TableSpot.Spot): Rig
	local model = ReplicatedStorage.Shared.Models.BallWheel:Clone() :: Model
	local scale = spot.radius / (model:GetAttribute("HR_Radius") :: number)
	local target = model:FindFirstChild("Target") :: Model
	-- Both turn, scale and stand on the Root part at their middle. Rojo's live sync leaves
	-- PrimaryPart empty, and without it Roblox uses the middle of whatever box fits the parts,
	-- which sinks the wheel into the table and puts the target on the wrong side.
	for _, piece in { model, target } do
		piece.PrimaryPart = piece:FindFirstChild("Root") :: BasePart
	end
	local bulbsA = model:FindFirstChild("BulbsA") :: BasePart
	local bulbsB = model:FindFirstChild("BulbsB") :: BasePart
	target.Parent = nil -- shown by setTarget
	model:ScaleTo(scale)
	target:ScaleTo(scale)
	model.Parent = parent

	local line = plain({
		Name = "BrakeLine",
		Size = Vector3.new((W.outer - 6.1) * scale, 0.05, 0.2 * scale),
		Color = Color3.new(1, 1, 1),
		Material = Enum.Material.Neon,
	})
	local balls: { [number]: Part } = {}
	local prize: { BasePart } = {}
	-- This player's own ball: a black and a white disc behind it, always facing the camera,
	-- draw a thick outline round it, and a tag floats above it.
	local function disc(name: string, size: number, color: Color3): Part
		return plain({
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.02, size, size),
			Color = color,
			Material = Enum.Material.Neon,
		})
	end
	local size = W.ball * 2 * scale
	local outline = {
		disc("MineBlack", size * 1.28, Color3.new(0, 0, 0)),
		disc("MineWhite", size * 1.85, Color3.new(1, 1, 1)),
	}
	local tag: BillboardGui = Create("BillboardGui", {
		Name = "You",
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(64, 34),
		StudsOffsetWorldSpace = Vector3.new(0, 0.95 * scale, 0),
		Children = {
			Create("TextLabel", {
				BackgroundColor3 = Theme.Color.PurpleBright,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromOffset(54, 26),
				Text = "YOU",
				TextSize = 16,
				FontFace = Theme.Font.Button,
				TextColor3 = Color3.new(1, 1, 1),
				Children = {
					Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
					Create("UIStroke", {
						Color = Color3.new(1, 1, 1),
						Thickness = 2.5,
						ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
					}),
				},
			}),
		},
	})

	local self = { Model = model, scale = scale, home = spot.centre } :: Rig

	-- Puts the whole wheel at `at`, `size` = 1 being its size on this table.
	function self:pose(at: CFrame, size: number)
		model:ScaleTo(scale * math.max(size, 0.02))
		model:PivotTo(at)
	end

	function self:point(angle: number, radius: number, height: number): Vector3
		return self.home
			* Vector3.new(math.cos(angle) * radius * scale, height * scale, math.sin(angle) * radius * scale)
	end

	function self:setBall(index: number, position: Vector3?): Part
		local ball = balls[index]
		if not ball then
			local color = BallWheel.COLORS[(index - 1) % #BallWheel.COLORS + 1]
			ball = plain({
				Name = `Ball_{index}`,
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * W.ball * 2 * scale,
				Color = color,
				Material = Enum.Material.SmoothPlastic,
				Reflectance = 0.08,
				CastShadow = true,
			})
			local r = W.ball * 0.7 * scale
			local top = Create("Attachment", { Position = Vector3.new(0, r, 0), Parent = ball })
			local bottom = Create("Attachment", { Position = Vector3.new(0, -r, 0), Parent = ball })
			Create("Trail", {
				Attachment0 = top,
				Attachment1 = bottom,
				Color = ColorSequence.new(color),
				Transparency = NumberSequence.new(0.35, 1),
				WidthScale = NumberSequence.new(1, 0.2),
				Lifetime = 0.28,
				LightEmission = 0.6,
				FaceCamera = true,
				Enabled = false,
				Parent = ball,
			})
			balls[index] = ball
		end
		if position then
			ball.Position = position
			ball.Parent = model
		else
			ball.Parent = nil
		end
		return ball
	end

	function self:setTrail(index: number, on: boolean)
		local ball = balls[index]
		local trail = ball and ball:FindFirstChildOfClass("Trail")
		if trail and trail.Enabled ~= on then
			trail.Enabled = on
		end
	end

	function self:dropBalls()
		for _, ball in balls do
			ball:Destroy()
		end
		table.clear(balls)
	end

	-- Marks the ball that belongs to this player.
	function self:setMine(index: number?)
		local ball = if index then balls[index] else nil
		tag.Adornee = ball :: any
		tag.Parent = (if ball then model else nil) :: any
		if ball then
			local eye = workspace.CurrentCamera.CFrame.Position
			for i, part in outline do
				-- A cylinder's flat side points along X.
				part.CFrame = CFrame.lookAt(ball.Position, eye)
					* CFrame.new(0, 0, 0.03 * i)
					* CFrame.Angles(0, math.rad(90), 0)
				part.Parent = model
			end
		else
			for _, part in outline do
				part.Parent = nil
			end
		end
	end

	function self:setTarget(angle: number?)
		if not angle then
			target.Parent = nil
			return
		end
		target:PivotTo(self.home * CFrame.Angles(0, -angle, 0))
		target.Parent = model
	end

	function self:setBrakeLine(angle: number?)
		if angle then
			line.CFrame = CFrame.new(self:point(angle, 6.95, 1.2))
				* self.home.Rotation
				* CFrame.Angles(0, -angle, 0)
			line.Parent = model
		else
			line.Parent = nil
		end
	end

	-- The bulbs round the rim take turns, `speed` times a second.
	local lit: number? = nil
	function self:setLights(on: boolean, clock: number, speed: number)
		local phase = if not on then 0 else 1 + math.floor(clock * speed) % 2
		if phase ~= lit then
			lit = phase
			bulbsA.Color = if phase == 1 then BULB_ON else BULB_OFF
			bulbsB.Color = if phase == 2 then BULB_ON else BULB_OFF
		end
	end

	-- The House Prize on the stand in the middle.
	function self:setPrize(count: number): { BasePart }
		for _, chip in prize do
			chip:Destroy()
		end
		table.clear(prize)
		for i = 1, count do
			local column = (i - 1) % 3
			local level = (i - 1) // 3
			local a = column / 3 * math.pi * 2
			local chip = ChipStacks.newPiece(1000)
			chip.CanQuery = false
			chip.CFrame = CFrame.new(self:point(a, 0.55 / scale, W.standHeight))
				* CFrame.new(0, 0.065 + level * 0.14, 0)
				* CFrame.Angles(0, i * 0.9, 0)
				* CFrame.Angles(0, 0, math.rad(90))
			chip.Parent = model
			table.insert(prize, chip)
		end
		return prize
	end

	function self:destroy()
		self:dropBalls()
		target:Destroy()
		for _, part in outline do
			part:Destroy()
		end
		line:Destroy()
		tag:Destroy()
		model:Destroy()
	end

	return self
end

return BallWheel
