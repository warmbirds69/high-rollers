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
	setTarget: (self: Rig, angle: number?, clock: number) -> (),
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
	local bulbsA = model:FindFirstChild("BulbsA") :: BasePart
	local bulbsB = model:FindFirstChild("BulbsB") :: BasePart
	target.Parent = nil -- shown by setTarget
	model:ScaleTo(scale)
	target:ScaleTo(scale)
	model.Parent = parent

	-- Hovers over the target, so it can be found at a glance.
	local gem = plain({
		Name = "TargetGem",
		Size = Vector3.one * 0.42 * scale,
		Color = Theme.Color.GoldBright,
		Material = Enum.Material.Neon,
	})
	local line = plain({
		Name = "BrakeLine",
		Size = Vector3.new((W.outer - 6.1) * scale, 0.05, 0.2 * scale),
		Color = Color3.new(1, 1, 1),
		Material = Enum.Material.Neon,
	})
	local balls: { [number]: Part } = {}
	local prize: { BasePart } = {}
	-- A column of light over the target, so it can be seen from any side of the table.
	local beam = plain({
		Name = "TargetBeam",
		Size = Vector3.new(2, 1.7, 0.5) * scale,
		Color = Theme.Color.GoldBright,
		Material = Enum.Material.Neon,
	})
	-- A small pill that floats above a part.
	local function sign(name: string, text: string, fill: Color3, ink: Color3, width: number): BillboardGui
		return Create("BillboardGui", {
			Name = name,
			AlwaysOnTop = true,
			Size = UDim2.fromOffset(width + 8, 30),
			StudsOffsetWorldSpace = Vector3.new(0, 0.95 * scale, 0),
			Children = {
				Create("TextLabel", {
					BackgroundColor3 = fill,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromOffset(width, 22),
					Text = text,
					TextSize = 13,
					FontFace = Theme.Font.Button,
					TextColor3 = ink,
					Children = {
						Create("UICorner", { CornerRadius = UDim.new(1, 0) }),
						Create("UIStroke", {
							Color = Theme.Color.Outline,
							Thickness = 2,
							ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
						}),
					},
				}),
			},
		})
	end
	local black = Color3.new(0, 0, 0)
	sign("StopHere", "STOP HERE", Theme.Color.Gold, Theme.Color.TextOnGold, 92).Parent = gem
	sign("TapHere", "TAP HERE", Color3.new(1, 1, 1), black, 84).Parent = line
	local tag = sign("You", "YOU", Theme.Color.PurpleBright, Color3.new(1, 1, 1), 46)
	local halo: Highlight = Create("Highlight", {
		Name = "MyBall",
		FillTransparency = 1,
		OutlineColor = Color3.new(1, 1, 1),
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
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
		halo.Adornee = ball :: any
		halo.Parent = (if ball then model else nil) :: any
	end

	function self:setTarget(angle: number?, clock: number)
		if not angle then
			target.Parent = nil
			gem.Parent = nil
			beam.Parent = nil
			return
		end
		target:PivotTo(self.home * CFrame.Angles(0, -angle, 0))
		target.Parent = model
		gem.CFrame = CFrame.new(self:point(angle, W.lanes[1], 1.5 + math.sin(clock * 3) * 0.12))
			* CFrame.Angles(0, clock * 2, 0)
			* CFrame.Angles(math.rad(45), 0, math.rad(35.3))
		gem.Parent = model
		beam.CFrame = CFrame.new(self:point(angle, 4.94, 1.15))
			* self.home.Rotation
			* CFrame.Angles(0, -angle, 0)
		beam.Transparency = 0.74 + math.sin(clock * 4) * 0.06
		beam.Parent = model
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
		gem:Destroy()
		beam:Destroy()
		halo:Destroy()
		line:Destroy()
		tag:Destroy()
		model:Destroy()
	end

	return self
end

return BallWheel
