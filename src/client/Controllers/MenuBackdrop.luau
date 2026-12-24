--!strict
-- The picture behind the menu: the real Gold Room with your own avatar sitting at the
-- table, seen by a camera that drifts slowly from side to side. Only this client has it.
-- "Reduce motion" holds the camera still.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local RoomAmbience = require(script.Parent.RoomAmbience)

local MenuBackdrop = {}

local SEAT = 9 -- beside the dealer: the shelves, the booth and the city behind you
-- Camera and what it looks at, measured from the seat (x right, y up, -z the way it faces).
local EYE = Vector3.new(-3, 5.2, -11)
local LOOK = Vector3.new(0, 2.7, 0)
local DRIFT = Vector3.new(1.3, 0.35, 0.5)
local FOV = 46

-- The R15 sit animation from Roblox's default Animate script.
local SIT_ANIMATION = "rbxassetid://2506281703"

local function seatAvatar(seat: BasePart)
	local player = Players.LocalPlayer
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromUserIdAsync(player.UserId)
	end)
	if not ok or not result then
		-- Studio test players have no Roblox avatar.
		Log.warn("Menu", `couldn't build your avatar: {tostring(result)}`)
		return
	end
	local model = result :: Model
	model.Name = "MenuAvatar"
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	if not (humanoid and root and root:IsA("BasePart")) then
		model:Destroy()
		return
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.EvaluateStateMachine = false -- it only has to sit there
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
		end
	end
	root.Anchored = true
	-- Where a Seat holds a sitting character.
	root.CFrame = seat.CFrame * CFrame.new(0, (seat.Size.Y + root.Size.Y) / 2 + 0.5, 0)
	model.Parent = Workspace

	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local animation = Instance.new("Animation")
	animation.AnimationId = SIT_ANIMATION
	local played, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if played and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Core
		track:Play(0)
	else
		Log.warn("Menu", `sit animation failed: {tostring(track)}`)
	end
end

function MenuBackdrop.start()
	local map = Workspace:WaitForChild(Environments.byId[Environments.default].mapName, 20)
	local seats = map and map:WaitForChild("TableSeats", 20)
	local seat = seats and seats:WaitForChild(`Seat_{SEAT}`, 20)
	if not (map and seat and seat:IsA("BasePart")) then
		Log.warn("Menu", "the Gold Room map is missing, so the menu has a plain background")
		return
	end

	local home = seat.CFrame
	local started = os.clock()
	RunService:BindToRenderStep("HR_MenuCamera", Enum.RenderPriority.Camera.Value + 1, function()
		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local still = Players.LocalPlayer:GetAttribute("HR_ReducedMotion") == true
		local t = if still then 0 else os.clock() - started
		local sway = Vector3.new(math.sin(t * 0.16), math.sin(t * 0.11), math.sin(t * 0.07)) * DRIFT
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = FOV
		camera.CFrame = CFrame.lookAt(home:PointToWorldSpace(EYE + sway), home:PointToWorldSpace(LOOK))
	end)

	task.spawn(seatAvatar, seat)
	RoomAmbience.start(map)
end

return MenuBackdrop
