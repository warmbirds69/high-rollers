--!nonstrict
-- Everyone's Table Chips as real chip towers in the room (drawn locally by every client
-- from each player's HR_Chips attribute, so they cost the server nothing).
--   * At the table: on the felt in front of the seat (Markers/CardArea_<n>).
--   * In the audience: on the floor beside the chair.
-- One chip piece per ChipRules.CHIPS_PER_PIECE chips, towers of TOWER_HEIGHT pieces
-- side by side. New chips drop onto the top, spent chips slide off, tall towers wobble,
-- and when a tower is full the next chip tips over into a new tower beside it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)

local ChipStacks = {}

local PIECE_H = 0.13
local PIECE_D = 0.8
local TOWER_GAP = 0.9
local WOBBLE_FROM = 28 -- pieces; taller towers sway
local MAX_DROPS = 12 -- animate at most this many new pieces at once

-- Colour bands up the tower: white, gold, purple, black (10 pieces each).
local BANDS = {
	Color3.fromRGB(236, 232, 224),
	Color3.fromRGB(212, 175, 55),
	Color3.fromRGB(123, 79, 224),
	Color3.fromRGB(24, 22, 28),
}
local EDGE = Color3.fromRGB(241, 210, 122)

type Stack = {
	userId: number,
	base: CFrame?, -- where the first tower stands (nil = not placed)
	folder: Folder,
	towers: { { BasePart } },
	shown: number, -- pieces drawn
	leaning: { [number]: boolean }, -- towers currently swaying
}

local stacks: { [number]: Stack } = {}
local root: Folder
local map: Instance
local context = nil

local function bandColor(level: number): Color3
	return BANDS[math.clamp(math.floor((level - 1) / 10) + 1, 1, #BANDS)]
end

local function newPiece(level: number): BasePart
	local piece = Instance.new("Part")
	piece.Name = "Chip"
	piece.Shape = Enum.PartType.Cylinder
	piece.Size = Vector3.new(PIECE_H, PIECE_D, PIECE_D)
	piece.Color = bandColor(level)
	piece.Material = Enum.Material.SmoothPlastic
	piece.Anchored = true
	piece.CanCollide = false
	piece.CanQuery = false
	piece.CanTouch = false
	piece.CastShadow = false
	-- A thin gold rim on every fifth chip so the tower reads as a stack.
	if level % 5 == 0 then
		local rim = Instance.new("SelectionBox")
		rim.Adornee = piece
		rim.LineThickness = 0.01
		rim.Color3 = EDGE
		rim.SurfaceTransparency = 1
		rim.Transparency = 0.4
		rim.Parent = piece
	end
	return piece
end

-- Where a user's towers stand: CFrame on the surface, X along the row of towers.
local function baseFor(userId: number): CFrame?
	if not context then
		return nil
	end
	local player = Players:GetPlayerByUserId(userId)
	local spot = player and Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	if not spot then
		return nil
	end
	if spot.kind == "table" then
		local markers = map:FindFirstChild("Markers")
		local area = markers and markers:FindFirstChild(`CardArea_{spot.index}`)
		if area and area:IsA("BasePart") then
			-- On the felt just inside the card area (towers fill towards the centre).
			return area.CFrame * CFrame.new(0, area.Size.Y / 2, -(area.Size.Z / 2 + 0.55))
		end
		return nil
	end
	local chair = context.audienceSpots[spot.index]
	if not chair then
		return nil
	end
	-- Floor beside the chair (the seat is about 1.8 studs above its riser).
	return chair.CFrame * CFrame.new(2.1, -1.75, -0.4)
end

-- The piece's resting CFrame: tower t (1-based), level l (1-based). Towers stand in a
-- grid three wide, rows running away from the base (towards the table centre / back).
local function slot(base: CFrame, tower: number, level: number): CFrame
	local col = (tower - 1) % 3
	local row = math.floor((tower - 1) / 3)
	return base
		* CFrame.new((col - 1) * TOWER_GAP, PIECE_H * (level - 0.5), -row * TOWER_GAP)
		* CFrame.Angles(0, 0, math.rad(90))
end

local function clearStack(stack: Stack)
	stack.folder:ClearAllChildren()
	table.clear(stack.towers)
	table.clear(stack.leaning)
	stack.shown = 0
end

local function render(stack: Stack, animate: boolean)
	local player = Players:GetPlayerByUserId(stack.userId)
	local balance = if player then player:GetAttribute("HR_Chips") else 0
	balance = if type(balance) == "number" then balance else 0
	local base = baseFor(stack.userId)
	if not base then
		clearStack(stack)
		stack.base = nil
		return
	end
	if not stack.base or (stack.base.Position - base.Position).Magnitude > 0.05 then
		-- Moved seats: rebuild at the new place without the drop animation.
		clearStack(stack)
		stack.base = base
		animate = false
	end

	local heights = ChipRules.towers(balance)
	local target = 0
	for _, h in heights do
		target += h
	end

	-- Remove pieces from the top down (spent chips slide off and fade).
	while stack.shown > target do
		local tower = stack.towers[#stack.towers]
		local piece = table.remove(tower)
		if #tower == 0 then
			table.remove(stack.towers)
		end
		stack.shown -= 1
		if piece then
			if animate then
				local away = piece.CFrame * CFrame.new(0, 0, 1.6)
				local tween = TweenService:Create(
					piece,
					TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{ CFrame = away, Transparency = 1 }
				)
				tween.Completed:Connect(function()
					piece:Destroy()
				end)
				tween:Play()
			else
				piece:Destroy()
			end
		end
	end

	-- Add pieces on top (new chips drop in; a new tower starts with a tip-over).
	local drops = 0
	while stack.shown < target do
		local towerIndex = math.floor(stack.shown / ChipRules.TOWER_HEIGHT) + 1
		local tower = stack.towers[towerIndex]
		if not tower then
			tower = {}
			stack.towers[towerIndex] = tower
		end
		local level = #tower + 1
		local piece = newPiece(level)
		local rest = slot(stack.base :: CFrame, towerIndex, level)
		local useTween = animate and drops < MAX_DROPS and (target - stack.shown) <= MAX_DROPS * 4
		if useTween then
			drops += 1
			local from
			if level == 1 and towerIndex > 1 then
				-- Tips over from the top of the full tower beside it.
				from = slot(stack.base :: CFrame, towerIndex - 1, ChipRules.TOWER_HEIGHT + 1)
					* CFrame.Angles(math.rad(80), 0, 0)
			else
				from = rest + Vector3.new(0, 2.5, 0)
			end
			piece.CFrame = from
			piece.Parent = stack.folder
			TweenService:Create(
				piece,
				TweenInfo.new(0.32 + drops * 0.04, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
				{ CFrame = rest }
			):Play()
		else
			piece.CFrame = rest
			piece.Parent = stack.folder
		end
		table.insert(tower, piece)
		stack.shown += 1
	end
end

local function track(player: Player)
	if stacks[player.UserId] then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = `Chips_{player.UserId}`
	folder.Parent = root
	local stack: Stack =
		{ userId = player.UserId, base = nil, folder = folder, towers = {}, shown = 0, leaning = {} }
	stacks[player.UserId] = stack
	player:GetAttributeChangedSignal("HR_Chips"):Connect(function()
		render(stack, true)
	end)
	player:GetAttributeChangedSignal("HR_Spot"):Connect(function()
		task.defer(render, stack, false)
	end)
	render(stack, false)
end

-- Gentle sway on tall towers: each piece leans a little more the higher it is.
local function wobble(now: number)
	for _, stack in stacks do
		local base = stack.base
		if base then
			for t, tower in stack.towers do
				local n = #tower
				if n < WOBBLE_FROM and stack.leaning[t] then
					-- Back below the sway height: stand straight again.
					stack.leaning[t] = nil
					for level, piece in tower do
						piece.CFrame = slot(base, t, level)
					end
				elseif n >= WOBBLE_FROM and tower[n] then
					stack.leaning[t] = true
					local amount = (n - WOBBLE_FROM + 1) / (ChipRules.TOWER_HEIGHT - WOBBLE_FROM + 1)
					local phase = now * 2.1 + t * 1.7 + stack.userId % 7
					local lean = math.sin(phase) * 0.06 * amount
					for level, piece in tower do
						local h = level / n
						piece.CFrame = slot(base, t, level)
							+ (base.RightVector * lean * h * h * 3 + base.LookVector * lean * 0.5 * h * h * 3)
					end
				end
			end
		end
	end
end

function ChipStacks.start(roomMap: Instance, roomContext)
	map = roomMap
	context = roomContext
	root = Instance.new("Folder")
	root.Name = "HR_ChipStacks"
	root.Parent = workspace
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	Players.PlayerRemoving:Connect(function(player)
		local stack = stacks[player.UserId]
		if stack then
			stack.folder:Destroy()
			stacks[player.UserId] = nil
		end
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 1 / 30 then
			accumulator = 0
			wobble(os.clock())
		end
	end)
end

return ChipStacks
