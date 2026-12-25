--!nonstrict
-- The big card of a game pass in the Robux shop: the pass's own picture on the left; name,
-- perks and the buy button in the middle; what you get, live, on the right. Everything on it is what the pass really gives
-- (Config/Passes `perks`): no made-up discounts, countdowns or numbers.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Assets = require(ReplicatedStorage.Shared.Config.Assets)
local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Motion = require(script.Parent.Parent.Core.Motion)
local Avatar = require(script.Parent.Avatar)
local NewBadge = require(script.Parent.NewBadge)
local PictureIcon = require(script.Parent.PictureIcon)

local PassCard = {}

local HEIGHT = 228
local PICTURE = 196
local INSET = (HEIGHT - PICTURE) / 2
local STAGE_W = 156 -- what you get, on the right
local CENTRE = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)

type Look = { top: Color3, bottom: Color3, light: Color3 }
local LOOKS: { [string]: Look } = {
	vip = {
		top = Color3.fromRGB(104, 70, 14),
		bottom = Color3.fromRGB(24, 16, 10),
		light = Theme.Color.GoldBright,
	},
	pictures = {
		top = Color3.fromRGB(78, 44, 156),
		bottom = Color3.fromRGB(20, 14, 36),
		light = Theme.Color.PurpleSoft,
	},
}

-- Beams of light turning slowly behind the picture.
local function beams(color: Color3): Frame
	local root: Frame = Create("Frame", {
		Name = "Beams",
		BackgroundTransparency = 1,
		AnchorPoint = CENTRE,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(HEIGHT - 24, HEIGHT - 24),
	})
	for i = 0, 5 do
		Create("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			AnchorPoint = CENTRE,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 0, 0, 16),
			Rotation = i * 30,
			Children = {
				Create("UIGradient", {
					Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, 1),
						NumberSequenceKeypoint.new(0.5, 0.72),
						NumberSequenceKeypoint.new(1, 1),
					}),
				}),
			},
			Parent = root,
		})
	end
	Motion.loop(root, 40, { Rotation = 360 })
	return root
end

local function goldChip(at: CFrame, parent: Instance)
	local function disc(height: number, width: number, color: Color3)
		local p = Instance.new("Part")
		p.Shape = Enum.PartType.Cylinder
		p.Size = Vector3.new(height, width, width)
		p.CFrame = at * CFrame.Angles(0, 0, math.pi / 2)
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		p.Anchored = true
		p.Parent = parent
	end
	disc(0.16, 0.9, Color3.fromRGB(214, 146, 24))
	disc(0.1, 0.93, Color3.fromRGB(255, 212, 104))
	disc(0.18, 0.6, Color3.fromRGB(240, 180, 56))
end

-- The VIP chair itself with a pile of gold chips on each side, turning in 3D.
local function chairStage(stage: Frame)
	local models = ReplicatedStorage.Shared:FindFirstChild("Models")
	local chairs = models and models:FindFirstChild("Chairs")
	local source = chairs and chairs:FindFirstChild("seat_vipgold")
	if not source then
		Style.art(
			"crown",
			130,
			{ AnchorPoint = CENTRE, Position = UDim2.fromScale(0.5, 0.5), Parent = stage }
		)
		return
	end
	local model = Instance.new("Model")
	for _, piece in source:GetChildren() do
		piece:Clone().Parent = model
	end
	local frame, size = model:GetBoundingBox()
	local floor = frame.Position - Vector3.new(0, size.Y / 2, 0)
	for side = -1, 1, 2 do
		for i = 0, if side < 0 then 5 else 3 do
			goldChip(CFrame.new(floor + Vector3.new(side * (size.X / 2 - 0.7), 0.1 + i * 0.19, -1.7)), model)
		end
	end
	local view: ViewportFrame = Create("ViewportFrame", {
		Name = "Chair",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Ambient = Color3.fromRGB(190, 170, 140),
		LightColor = Color3.fromRGB(255, 240, 210),
		Parent = stage,
	})
	model.Parent = view
	local camera = Instance.new("Camera")
	camera.FieldOfView = 24
	camera.Parent = view
	view.CurrentCamera = camera
	local middle = frame.Position
	local far = size.Y * 3.3
	local function look(angle: number)
		local from = CFrame.Angles(0, angle, 0) * Vector3.new(0, 0.22, -1).Unit
		camera.CFrame = CFrame.lookAt(middle + from * far, middle)
		view.LightDirection = CFrame.Angles(0, angle, 0) * Vector3.new(0.5, -1, 1)
	end
	if Motion.isReduced() then
		look(0.45)
		return
	end
	-- Swings from side to side, so its back is never what you see. From the clock, so a redrawn
	-- shop carries on where it was.
	local function step()
		look(math.sin(os.clock() * 0.7) * 0.75)
	end
	step()
	local connection = RunService.RenderStepped:Connect(step)
	view.Destroying:Connect(function()
		connection:Disconnect()
	end)
end

local function photo(image: number, at: UDim2, turn: number, order: number): Frame
	return Create("Frame", {
		Name = "Photo",
		BackgroundColor3 = WHITE,
		AnchorPoint = CENTRE,
		Position = at,
		Rotation = turn,
		Size = UDim2.fromOffset(118, 88),
		ZIndex = order,
		Children = {
			Style.corner(8),
			Chunky.outline(2),
			Create("ImageLabel", {
				BackgroundColor3 = Theme.Color.CardRaised,
				Position = UDim2.fromOffset(6, 6),
				Size = UDim2.new(1, -12, 1, -12),
				Image = `rbxassetid://{image}`,
				ScaleType = Enum.ScaleType.Crop,
				Children = { Style.corner(5) },
			}),
		},
	})
end

-- Pictures of our own rooms, posted by you.
local function pictureStage(stage: Frame)
	photo(Assets.RoomYacht, UDim2.new(0.5, 16, 0.5, -54), 7, 2).Parent = stage
	photo(Assets.RoomGoldRoom, UDim2.new(0.5, 0, 0.5, 16), -6, 3).Parent = stage
	local face = Avatar.new({ userId = Players.LocalPlayer.UserId, size = 44, ring = "gold" }).Instance
	face.AnchorPoint = CENTRE
	face.Position = UDim2.new(0.5, 46, 0.5, 76)
	face.ZIndex = 4
	face.Parent = stage
end

local STAGES: { [string]: (Frame) -> () } = { vip = chairStage, pictures = pictureStage }

export type Props = {
	pass: Passes.Pass,
	order: number,
	new: boolean,
	action: GuiObject?, -- the buy button
}

function PassCard.new(props: Props): Frame
	local pass = props.pass
	local look = LOOKS[pass.id] or LOOKS.vip
	local stage: Frame = Create("Frame", {
		Name = "Stage",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 0),
		Size = UDim2.new(0, STAGE_W, 1, 0),
		Children = { beams(look.light) },
	})
	local build = STAGES[pass.id]
	if build then
		build(stage)
	end

	local name = Style.text("Title", pass.name, { TextSize = 32, TextColor3 = WHITE, LayoutOrder = 1 })
	Create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(WHITE, look.light),
		Parent = name,
	})
	Chunky.ink(name, 2.5)
	local side: Frame = Create("Frame", {
		Name = "Text",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(INSET * 2 + PICTURE, 0),
		Size = UDim2.new(1, -(INSET * 2 + PICTURE), 1, 0),
		Children = {
			Style.list(
				Enum.FillDirection.Vertical,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Create("Frame", {
				Name = "Name",
				BackgroundTransparency = 1,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 36),
				LayoutOrder = 1,
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						12,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					name,
					if props.new then NewBadge.new(14, { LayoutOrder = 2 }) else nil :: any,
				},
			}),
		},
	})
	for i, perk in pass.perks do
		Create("Frame", {
			Name = "Perk",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 22),
			LayoutOrder = 1 + i,
			Children = {
				Style.list(
					Enum.FillDirection.Horizontal,
					8,
					Enum.HorizontalAlignment.Left,
					Enum.VerticalAlignment.Center
				),
				if perk.art then Style.art(perk.art, 22, { LayoutOrder = 1 }) else PictureIcon.new(20),
				Style.text("BodyStrong", perk.text, { LayoutOrder = 2, TextSize = 17, TextColor3 = WHITE }),
			},
			Parent = side,
		})
	end
	if props.action then
		props.action.LayoutOrder = 100
		props.action.Parent = side
	end

	return Create("Frame", {
		Name = pass.id,
		BackgroundColor3 = WHITE,
		Size = UDim2.new(1, 0, 0, HEIGHT),
		LayoutOrder = props.order,
		Children = {
			Style.corner(Theme.Radius.Card),
			Create("UIGradient", { Rotation = 60, Color = ColorSequence.new(look.top, look.bottom) }),
			Chunky.outline(2),
			Chunky.rim(look.light),
			Create("ImageLabel", {
				Name = "Picture",
				BackgroundColor3 = look.bottom,
				Position = UDim2.fromOffset(INSET, INSET),
				Size = UDim2.fromOffset(PICTURE, PICTURE),
				Image = `rbxassetid://{pass.image}`,
				Children = {
					Style.corner(Theme.Radius.Pill), -- round, as Roblox shows it
					Chunky.outline(2),
					Chunky.rim(look.light),
				},
			}),
			stage,
			side,
		},
	})
end

return PassCard
