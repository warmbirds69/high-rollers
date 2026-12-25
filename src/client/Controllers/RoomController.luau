--!strict
-- Runs only in a room server (ReplicatedStorage.HR_Room exists). Players never walk:
--   * movement and jumping are switched off (the server also locks the Humanoid)
--   * the camera shows the room view, cutting to whoever talks (RoomCamera)
--   * the room header (top) and the seat row (bottom) are shown
-- In the Lounge this controller does nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardDecks = require(ReplicatedStorage.Shared.Config.CardDecks)
local Places = require(ReplicatedStorage.Shared.Config.Places)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local RoomHeader = require(script.Parent.Parent.UI.Screens.RoomHeader)
local SeatRow = require(script.Parent.Parent.UI.Screens.SeatRow)
local RoomAmbience = require(script.Parent.RoomAmbience)
local RoomMotion = require(script.Parent.RoomMotion)
local RoomCamera = require(script.Parent.RoomCamera)
local RoomContext = require(script.Parent.RoomContext)
local HeadBadges = require(script.Parent.Parent.UI.Screens.HeadBadges)
local ManagePanel = require(script.Parent.Parent.UI.Screens.ManagePanel)
local PanelHost = require(script.Parent.Parent.UI.Screens.PanelHost)
local PlayAgainPanel = require(script.Parent.Parent.UI.Screens.PlayAgainPanel)
local GamePicker = require(script.Parent.Parent.UI.Screens.GamePicker)
local ShopPanel = require(script.Parent.Parent.UI.Screens.ShopPanel)
local FinalCardTable = require(script.Parent.FinalCardTable)
local GoldenGame = require(script.Parent.GoldenGame)
local HandsOffTable = require(script.Parent.HandsOffTable)
local JokerTable = require(script.Parent.JokerTable)
local MeltdownTable = require(script.Parent.MeltdownTable)
local DealersRunTable = require(script.Parent.DealersRunTable)
local DealerController = require(script.Parent.DealerController)
local ChipStacks = require(script.Parent.ChipStacks)
local SeatAuras = require(script.Parent.SeatAuras)
local SeatStyles = require(script.Parent.SeatStyles)
local Entrances = require(script.Parent.Entrances)
local MapChanger = require(script.Parent.MapChanger)
local ReactionRail = require(script.Parent.ReactionRail)
local UIController = require(script.Parent.UIController)
local Toast = require(script.Parent.Parent.UI.Components.Toast)

local RoomController = {}

local function findRoomFolder(): Instance?
	if Places.kindOf(game.PlaceId) == "Lounge" then
		return nil -- never a room, even if an old HR_Room was saved into the Lounge file
	end
	local folder = ReplicatedStorage:FindFirstChild("HR_Room")
	if folder then
		return folder
	end
	-- Room place, or an unpublished place file: the folder may still be replicating.
	return ReplicatedStorage:WaitForChild("HR_Room", 5)
end

-- The map in Workspace. Not by name: it may be changing (server MapSwitch) as we arrive.
local function findMap(): Model
	while true do
		for _, child in workspace:GetChildren() do
			if child:IsA("Model") and child:GetAttribute("HR_EnvironmentId") ~= nil then
				return child
			end
		end
		workspace.ChildAdded:Wait()
	end
end

-- Roblox's own sit pose starts from an event that is often missed here, because the server
-- seats a character the moment it spawns; the player then stands in the chair. Everyone in
-- a room is always seated, so play the pose ourselves (the avatar's own one when it has it).
local SIT_ANIMATION = "rbxassetid://2506281703"

local function playSitPose(character: Model, humanoid: Humanoid)
	local animator = humanoid:WaitForChild("Animator", 10)
	local animate = character:WaitForChild("Animate", 5)
	if not (animator and animator:IsA("Animator")) then
		return
	end
	local sit = animate and animate:FindFirstChild("sit")
	local own = sit and sit:FindFirstChildWhichIsA("Animation")
	local animation = Instance.new("Animation")
	animation.AnimationId = if own then own.AnimationId else SIT_ANIMATION
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok or not track then
		Log.warn("Room", `sit pose failed: {tostring(track)}`)
		return
	end
	track.Looped = true
	track.Priority = Enum.AnimationPriority.Idle -- over the standing idle, under drinks and emotes
	track:Play(0)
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
			playSitPose(character, humanoid)
		end
	end
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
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

		local map = findMap()
		local marker = map:WaitForChild("Markers"):WaitForChild("RoomCamera") :: BasePart
		RoomCamera.start(marker, folder)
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

		RoomContext.set({
			folder = folder,
			tableSeats = tableSeats,
			audienceSpots = audienceSpots,
			hostSeat = env.hostSeat,
		})
		HeadBadges.start()
		ChipStacks.start(map, RoomContext.get())
		SeatStyles.start(RoomContext.get(), marker)
		SeatAuras.start() -- after SeatStyles: auras fit themselves to the chair
		Entrances.start()
		-- Only the table talks: tell me when my mic is switched off in the audience.
		local me = Players.LocalPlayer
		local wasOff = false
		local function onAudienceMic()
			local off = me:GetAttribute("HR_AudienceMic") == false
			if off and not wasOff then
				local how = if RoomContext.isStaff(me)
					then "press Quick seat"
					else "raise your hand for a seat"
				Toast.show(`Audience mics are off. Use chat, or {how} to talk.`, "info", 4)
			end
			wasOff = off
		end
		me:GetAttributeChangedSignal("HR_AudienceMic"):Connect(onAudienceMic)
		onAudienceMic()
		local rail = UIController.rail
		if rail then
			local shopButton = rail:add("ChipShop", "shop", "Shop", "Spend chips and Credits", 3, true)
			shopButton.Activated:Connect(ShopPanel.toggle)
			ShopPanel.watchNew(function(on)
				shopButton:setNew(on)
			end)
			ReactionRail.start(rail) -- emote plays, click to chug, Q to toast
			ManagePanel.start(rail, {
				folder = folder,
				openGames = GamePicker.open,
				openPlayers = function()
					local playersPanel = UIController.playersPanel
					if playersPanel then
						PanelHost.show(playersPanel)
					end
				end,
			})
		end
		NetClient.on("Deck_Pictures", CardDecks.setPictures) -- on the backs of players' cards
		HandsOffTable.start(map) -- the table games
		JokerTable.start(map)
		MeltdownTable.start(map)
		DealersRunTable.start(map)
		FinalCardTable.start(map)
		GoldenGame.start(map)
		PlayAgainPanel.start()
		MapChanger.start(folder)
		DealerController.start() -- the dealer's idle moves
		task.spawn(RoomAmbience.start, map) -- decoration only: never holds up the room
		task.spawn(RoomMotion.start)
		RoomHeader.new({
			folder = folder,
			tableSeats = tableSeats,
			audienceSpots = audienceSpots,
			hostSeat = env.hostSeat,
		})
		SeatRow.new({
			folder = folder,
			tableSeats = tableSeats,
			hostSeat = env.hostSeat,
		})
		GamePicker.start(folder, env.tableSeats)
	end)
end

return RoomController
