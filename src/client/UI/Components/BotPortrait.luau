--!nonstrict
-- Round portrait of the AI players' character: the robot's real head and shoulders,
-- copied from the character sitting at the table (server TableBots), so it always matches the model.
-- The character can arrive after the match starts; the picture fills in when it does.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)

local BOTS_FOLDER = "HR_TableBots"
local FOV = 30
local BUST = { "Head", "UpperTorso", "LeftUpperArm", "RightUpperArm" }

local BotPortrait = {}

-- Head and shoulders, copied and moved so the head is at the origin, plus the head's
-- height. Nil until a complete character is in the room.
local function copyBust(): (Model?, number)
	local folder = Workspace:FindFirstChild(BOTS_FOLDER)
	local bot = folder and folder:FindFirstChildWhichIsA("Model")
	local head = bot and bot:FindFirstChild("Head")
	if not (bot and head and head:IsA("BasePart")) then
		return nil, 0
	end
	local model = Instance.new("Model")
	local home = head.CFrame:Inverse()
	for _, name in BUST do
		local part = bot:FindFirstChild(name)
		if not (part and part:IsA("BasePart")) then
			model:Destroy()
			return nil, 0
		end
		local copy = part:Clone()
		for _, d in copy:GetDescendants() do
			if d:IsA("JointInstance") or d:IsA("Constraint") then
				d:Destroy()
			end
		end
		copy.Anchored = true
		copy.CFrame = home * part.CFrame
		copy.Parent = model
	end
	return model, head.Size.Y
end

function BotPortrait.new(size: number): ViewportFrame
	local camera = Instance.new("Camera")
	camera.FieldOfView = FOV
	local view: ViewportFrame = Create("ViewportFrame", {
		Name = "BotPortrait",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = Theme.Color.PurpleDeep,
		Ambient = Color3.fromRGB(125, 125, 125),
		LightColor = Color3.fromRGB(165, 162, 156),
		LightDirection = Vector3.new(0.6, -0.8, 1),
		CurrentCamera = camera,
		Children = { camera, Style.corner(Theme.Radius.Pill), Style.stroke(Theme.Color.Line, 2, 0) },
	})
	task.spawn(function()
		-- Wait for the row to be parented, then stop trying once it is gone.
		task.wait()
		while view.Parent do
			local model, height = copyBust()
			if model then
				-- Heads face -Z; look from slightly to one side and above.
				local target = Vector3.new(0, -0.3 * height, 0)
				local from = target + Vector3.new(0.15, 0.12, -1).Unit * height * 3.9
				camera.CFrame = CFrame.lookAt(from, target)
				model.Parent = view
				return
			end
			task.wait(0.5)
		end
	end)
	return view
end

return BotPortrait
