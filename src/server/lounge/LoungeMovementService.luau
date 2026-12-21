--!strict
-- The Lounge is the one place where players walk. Rooms switch walking off in
-- StarterPlayer, and if a room build was ever synced or published into the Lounge
-- file those settings stick. So every Lounge character gets walking set here.

local Players = game:GetService("Players")

local WALK_SPEED = 16
local JUMP_POWER = 50

local LoungeMovementService = {}

local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.WalkSpeed = WALK_SPEED
		humanoid.UseJumpPower = true
		humanoid.JumpPower = JUMP_POWER
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root and root:IsA("BasePart") then
		root.Anchored = false
	end
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

function LoungeMovementService.init()
	Players.PlayerAdded:Connect(onPlayer)
end

function LoungeMovementService.start()
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

return LoungeMovementService
