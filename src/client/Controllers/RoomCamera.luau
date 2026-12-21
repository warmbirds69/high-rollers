--!strict
-- Room camera. No free camera: either the wide room view (map marker RoomCamera) or
-- a shot from in front of whoever is talking, like a podcast cut.
--
-- Speaker cuts are made on this client from Roblox voice levels (VoiceController):
--   * the loudest current speaker gets the shot
--   * a shot is held at least MIN_SHOT seconds before cutting to someone else
--   * after RETURN_DELAY seconds of quiet it eases back to the room view
-- Shared, server-coordinated cuts and a "fixed view" preference are milestone 7.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local VoiceController = require(script.Parent.VoiceController)

local RoomCamera = {}

local MIN_HORIZONTAL_FOV = 78
local BASE_FOV = 50
local MAX_FOV = 80
local SHOT_FOV = 42
local SHOT_DISTANCE = 6.5 -- studs in front of the speaker's face
local SHOT_HEIGHT = 0.6 -- camera slightly above eye level
local MIN_SHOT = 2.5
local RETURN_DELAY = 2.5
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

function RoomCamera.start(marker: BasePart)
	local focus: number? = nil -- userId on screen, nil = room view
	local shotStarted = 0
	local quietSince: number? = nil
	local current: CFrame? = nil
	local currentFov = BASE_FOV

	local function loudestSpeaker(): number?
		local best, bestLevel = nil, 0
		for _, player in Players:GetPlayers() do
			if VoiceController.isSpeaking(player.UserId) then
				local level = VoiceController.level(player.UserId)
				if level >= bestLevel then
					best, bestLevel = player.UserId, level
				end
			end
		end
		return best
	end

	local function decide(now: number)
		local speaker = loudestSpeaker()
		if speaker then
			quietSince = nil
			local canCut = now - shotStarted >= MIN_SHOT
			-- Cut when: nothing on screen, the person on screen went quiet, or two
			-- people keep talking over each other (alternate, slowly).
			local focusQuiet = focus ~= nil and not VoiceController.isSpeaking(focus)
			local overlap = now - shotStarted >= MIN_SHOT * 2
			if focus == nil or (speaker ~= focus and canCut and (focusQuiet or overlap)) then
				focus, shotStarted = speaker, now
			end
		elseif focus then
			quietSince = quietSince or now
			if now - (quietSince :: number) >= RETURN_DELAY and now - shotStarted >= MIN_SHOT then
				focus, quietSince = nil, nil
			end
		end
	end

	RunService:BindToRenderStep("HR_RoomCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end
		decide(os.clock())

		local target: CFrame = marker.CFrame
		local targetFov = roomFov(camera)
		if focus then
			local shot = shotFor(focus)
			if shot then
				target = shot
				targetFov = SHOT_FOV
			else
				focus = nil
			end
		end

		local alpha = 1 - math.exp(-dt * EASE)
		current = if current then (current :: CFrame):Lerp(target, alpha) else target
		currentFov += (targetFov - currentFov) * alpha
		camera.CFrame = current :: CFrame
		camera.FieldOfView = currentFov
	end)
end

return RoomCamera
