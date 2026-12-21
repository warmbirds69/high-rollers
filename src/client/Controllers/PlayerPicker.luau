--!strict
-- Hover a player in the 3D world to outline them; click or tap to open their
-- profile card next to them. Works in rooms and the Lounge.
-- Clicks that land on UI are left to the UI (the "processed" flag).

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ProfileCard = require(script.Parent.Parent.UI.Screens.ProfileCard)

local PlayerPicker = {}

local MAX_DISTANCE = 300

local highlight: Highlight? = nil

local function playerAt(screen: Vector2): Player?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {}
	local result = workspace:Raycast(ray.Origin, ray.Direction * MAX_DISTANCE, params)
	if not result then
		return nil
	end
	local model = result.Instance:FindFirstAncestorOfClass("Model")
	while model do
		local player = Players:GetPlayerFromCharacter(model)
		if player then
			return player
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- The player under a screen point (nil = none). Also used by the drink click (ReactionRail).
PlayerPicker.playerAt = playerAt

local function getHighlight(): Highlight
	if highlight and highlight.Parent then
		return highlight
	end
	local h = Instance.new("Highlight")
	h.Name = "HR_HoverOutline"
	h.FillTransparency = 1
	h.OutlineColor = Color3.new(1, 1, 1)
	h.OutlineTransparency = 0
	h.DepthMode = Enum.HighlightDepthMode.Occluded
	h.Enabled = false
	h.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	highlight = h
	return h
end

-- GetMouseLocation includes the top bar inset; ViewportPointToRay wants viewport space.
local function mouseViewport(): Vector2
	return UserInputService:GetMouseLocation()
end

function PlayerPicker.start()
	local hovered: Player? = nil
	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		elapsed += dt
		if elapsed < 1 / 20 or not UserInputService.MouseEnabled then
			return
		end
		elapsed = 0
		local player = playerAt(mouseViewport())
		if player ~= hovered then
			hovered = player
			local h = getHighlight()
			h.Adornee = if player then player.Character else nil
			h.Enabled = player ~= nil
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local isClick = input.UserInputType == Enum.UserInputType.MouseButton1
		local isTap = input.UserInputType == Enum.UserInputType.Touch
		if not (isClick or isTap) then
			return
		end
		-- Touch positions are in GUI space (below the top bar inset): convert to viewport.
		local inset = GuiService:GetGuiInset()
		local point = if isClick
			then mouseViewport()
			else Vector2.new(input.Position.X, input.Position.Y) + inset
		local player = playerAt(point)
		if player then
			ProfileCard.openAt(player.UserId, point)
		end
	end)
end

return PlayerPicker
