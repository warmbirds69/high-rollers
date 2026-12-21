--!strict
-- Runs only in a room server (ReplicatedStorage.HR_Room exists). Players never walk:
--   * movement and jumping are switched off (the server also locks the Humanoid)
--   * the camera is fixed on the room view from the map's Markers/RoomCamera
--   * the seat bar is shown
-- In the Lounge this controller does nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Places = require(ReplicatedStorage.Shared.Config.Places)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local SeatBar = require(script.Parent.Parent.UI.Screens.SeatBar)
local UIController = require(script.Parent.UIController)

local RoomController = {}

-- The room view keeps at least this much width in view on narrow screens.
local MIN_HORIZONTAL_FOV = 78
local BASE_FOV = 50
local MAX_FOV = 80

local function findRoomFolder(): Instance?
	local folder = ReplicatedStorage:FindFirstChild("HR_Room")
	if folder or Places.kindOf(game.PlaceId) == "Lounge" then
		return folder
	end
	-- Room place, or an unpublished place file: the folder may still be replicating.
	return ReplicatedStorage:WaitForChild("HR_Room", 5)
end

local function disableControls()
	local player = Players.LocalPlayer
	local playerScripts = player:WaitForChild("PlayerScripts")
	local ok, err = pcall(function()
		local module = playerScripts:WaitForChild("PlayerModule", 10)
		if module and module:IsA("ModuleScript") then
			local playerModule = (require :: any)(module)
			playerModule:GetControls():Disable()
		end
	end)
	if not ok then
		Log.warn("Room", `could not switch off controls: {err}`)
	end

	local function onCharacter(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			-- Jumping is what gets a seated character out of a seat.
			humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

local function fieldOfView(camera: Camera): number
	local size = camera.ViewportSize
	local aspect = if size.Y > 0 then size.X / size.Y else 16 / 9
	local needed = 2 * math.deg(math.atan(math.tan(math.rad(MIN_HORIZONTAL_FOV / 2)) / aspect))
	return math.clamp(needed, BASE_FOV, MAX_FOV)
end

local function lockCamera(marker: BasePart)
	RunService:BindToRenderStep("HR_RoomCamera", Enum.RenderPriority.Camera.Value + 1, function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		if camera.CameraType ~= Enum.CameraType.Scriptable then
			camera.CameraType = Enum.CameraType.Scriptable
		end
		camera.CFrame = marker.CFrame
		camera.FieldOfView = fieldOfView(camera)
	end)
end

function RoomController.start()
	task.spawn(function()
		local folder = findRoomFolder()
		if not folder then
			return
		end
		local envId = folder:GetAttribute("EnvironmentId")
		local env = Environments.byId[if type(envId) == "string" then envId else Environments.default]
		assert(env, `unknown environment {tostring(envId)}`)

		local map = workspace:WaitForChild(env.mapName)
		local marker = map:WaitForChild("Markers"):WaitForChild("RoomCamera") :: BasePart
		lockCamera(marker)
		disableControls()

		local tableFolder = map:WaitForChild("TableSeats")
		local audienceFolder = map:WaitForChild("AudienceSpots")
		local tableSeats: { BasePart } = {}
		local audienceSpots: { BasePart } = {}
		for i = 1, env.tableSeats do
			tableSeats[i] = tableFolder:WaitForChild(`Seat_{i}`) :: BasePart
		end
		for i = 1, env.audienceSpots do
			audienceSpots[i] = audienceFolder:WaitForChild(`Spot_{i}`) :: BasePart
		end

		local topBar = UIController.topBar
		if topBar then
			local function showInfo()
				local name = folder:GetAttribute("RoomName")
				local code = folder:GetAttribute("JoinCode")
				topBar:setRoomInfo(
					if type(name) == "string" and name ~= "" then name else env.displayName,
					if type(code) == "string" then code else "",
					folder:GetAttribute("Private") == true
				)
			end
			folder:GetAttributeChangedSignal("RoomName"):Connect(showInfo)
			folder:GetAttributeChangedSignal("JoinCode"):Connect(showInfo)
			showInfo()
		end

		SeatBar.new({
			tableSeats = tableSeats,
			audienceSpots = audienceSpots,
			hostSeat = env.hostSeat,
			hostUserId = function()
				local id = folder:GetAttribute("HostUserId")
				return if type(id) == "number" then id else 0
			end,
		})
	end)
end

return RoomController
