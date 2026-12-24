--!strict
-- Room camera. No free camera: either the wide room view (map marker RoomCamera) or
-- a shot from in front of whoever is talking, like a podcast cut.
-- The cut is decided on the server (CameraDirector + CameraRules) so everyone in the
-- room sees the same shot; this module only frames it and eases between shots.
-- Settings > "Camera follows speakers" off keeps the fixed room view.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local RoomCamera = {}

local MIN_HORIZONTAL_FOV = 78
local BASE_FOV = 50
local MAX_FOV = 80
-- The speaker's head and arms in the middle of the picture, with the table in front of them
-- and the people beside them in view (ayds's reference: about 9.5 studs tall at the speaker).
local SHOT_FOV = 47
local SHOT_DISTANCE = 11 -- studs in front of the speaker's face
local SHOT_HEIGHT = 2.3 -- high enough to see the speaker over tall chip towers
local EASE = 3.5 -- higher = faster camera moves

local function roomFov(camera: Camera): number
	local size = camera.ViewportSize
	local aspect = if size.Y > 0 then size.X / size.Y else 16 / 9
	local needed = 2 * math.deg(math.atan(math.tan(math.rad(MIN_HORIZONTAL_FOV / 2)) / aspect))
	return math.clamp(needed, BASE_FOV, MAX_FOV)
end

-- Camera CFrame in front of a seated player's face, or nil if they have no body.
local function shotFor(userId: number): CFrame?
	local player = Players:GetPlayerByUserId(userId)
	local character = player and player.Character
	local head = character and character:FindFirstChild("Head")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not (head and head:IsA("BasePart") and root and root:IsA("BasePart")) then
		return nil
	end
	local facing = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if facing.Magnitude < 0.1 then
		return nil
	end
	facing = facing.Unit
	local face = head.Position
	local eye = face + facing * SHOT_DISTANCE + Vector3.new(0, SHOT_HEIGHT, 0)
	return CFrame.lookAt(eye, face + Vector3.new(0, 0.1, 0))
end

-- Short cinematic shots (table games): while set, the camera eases to this shot
-- instead of the room view. `get` is called every frame so a shot can follow something.
export type Shot = { get: () -> CFrame, fov: number, ease: number }
local cinematic: Shot? = nil
local shakeUntil = 0
local shakeStrength = 0

function RoomCamera.setShot(shot: Shot?)
	cinematic = shot
end

-- A camera shake that fades over `duration` seconds.
function RoomCamera.kick(strength: number, duration: number)
	shakeStrength = strength
	shakeUntil = os.clock() + duration
end

-- A slight, slow wave of the picture, gone after `duration` seconds.
local WAVE_ROLL, WAVE_FOV = math.rad(0.45), 0.3
local waveFrom, waveTime = 0, 0

function RoomCamera.wave(duration: number)
	waveFrom, waveTime = os.clock(), duration
end

-- "Pin camera" on a player's card: keep this player in the picture, only on this screen,
-- until unpinned or they leave. Table-game shots still take over while they run.
local pinnedUser: number? = nil

function RoomCamera.pin(userId: number?)
	pinnedUser = userId
end

function RoomCamera.pinned(): number?
	return pinnedUser
end

Players.PlayerRemoving:Connect(function(player)
	if player.UserId == pinnedUser then
		pinnedUser = nil
	end
end)

function RoomCamera.start(marker: BasePart, folder: Instance)
	local current: CFrame? = nil
	local currentFov = BASE_FOV

	-- Who to show: whoever this player pinned, else the room's shared cut (server CameraDirector), unless this
	-- player turned "Camera follows speakers" off in Settings.
	local function sharedFocus(): number?
		if pinnedUser then
			return pinnedUser
		end
		if Players.LocalPlayer:GetAttribute("HR_FollowSpeakers") == false then
			return nil
		end
		local focus = folder:GetAttribute("CameraFocus")
		return if type(focus) == "number" and focus ~= 0 then focus else nil
	end

	RunService:BindToRenderStep("HR_RoomCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end

		local target: CFrame = marker.CFrame
		local targetFov = roomFov(camera)
		local focus = sharedFocus()
		if focus then
			local shot = shotFor(focus)
			if shot then
				target = shot
				targetFov = SHOT_FOV
			end
		end

		local ease = EASE
		local shot = cinematic
		if shot then
			target = shot.get()
			targetFov = shot.fov
			ease = shot.ease
		end
		local alpha = 1 - math.exp(-dt * ease)
		current = if current then (current :: CFrame):Lerp(target, alpha) else target
		currentFov += (targetFov - currentFov) * alpha
		local view = current :: CFrame
		local left = shakeUntil - os.clock()
		if left > 0 then
			local a = shakeStrength * math.min(1, left * 3)
			view *= CFrame.new((math.random() - 0.5) * a, (math.random() - 0.5) * a, 0) * CFrame.Angles(
				0,
				0,
				(math.random() - 0.5) * a * 0.05
			)
		end
		local fov = currentFov
		local p = if waveTime > 0 then (os.clock() - waveFrom) / waveTime else 1
		if p < 1 then
			local strength = math.sin(math.pi * p) ^ 2
			view *= CFrame.Angles(0, 0, math.sin(p * math.pi * 4) * WAVE_ROLL * strength)
			fov += math.sin(p * math.pi * 6) * WAVE_FOV * strength
		end
		camera.CFrame = view
		camera.FieldOfView = fov
	end)
end

return RoomCamera
