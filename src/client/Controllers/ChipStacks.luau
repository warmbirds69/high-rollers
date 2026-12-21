--!nonstrict
-- Everyone's Table Chips as real chip towers in the room (drawn locally by every client
-- from each player's HR_Chips attribute, so they cost the server nothing).
--   * At the table: on the felt in front of the seat (Markers/CardArea_<n>).
--   * In the audience: on the floor beside the chair.
-- The stack counts like real chips (ChipRules.towers): the balance in 1,000 / 500 / 100 /
-- 25 / 5 / 1 chips, largest first, each value in its own towers. Spending takes those
-- chips off (big chips are broken into change), so the stack always matches the balance.
-- New chips drop on, spent chips slide off, and tall towers sway.
-- Each chip is a coloured body with a lighter face inlay and six edge spots, like a
-- casino chip; the spots are welded to the body so the chip moves as one piece.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)

local ChipStacks = {}

local PIECE_H = 0.14
local PIECE_D = 0.8
local TOWER_GAP = 0.92
local COLUMNS = 4
local WOBBLE_FROM = 14 -- chips; taller towers sway
local MAX_DROPS = 10 -- animate at most this many new chips at once

-- Chip colours by value: body, face inlay, edge spots.
local STYLE: { [number]: { body: Color3, face: Color3, spot: Color3 } } = {
	[1000] = {
		body = Color3.fromRGB(212, 175, 55),
		face = Color3.fromRGB(241, 216, 140),
		spot = Color3.fromRGB(24, 22, 28),
	},
	[500] = {
		body = Color3.fromRGB(110, 66, 210),
		face = Color3.fromRGB(176, 140, 255),
		spot = Color3.fromRGB(245, 242, 236),
	},
	[100] = {
		body = Color3.fromRGB(26, 24, 30),
		face = Color3.fromRGB(60, 56, 66),
		spot = Color3.fromRGB(212, 175, 55),
	},
	[25] = {
		body = Color3.fromRGB(28, 122, 78),
		face = Color3.fromRGB(96, 178, 132),
		spot = Color3.fromRGB(245, 242, 236),
	},
	[5] = {
		body = Color3.fromRGB(176, 30, 44),
		face = Color3.fromRGB(226, 96, 104),
		spot = Color3.fromRGB(245, 242, 236),
	},
	[1] = {
		body = Color3.fromRGB(236, 232, 224),
		face = Color3.fromRGB(255, 255, 255),
		spot = Color3.fromRGB(123, 79, 224),
	},
}

type Tower = { value: number, pieces: { BasePart } }

type Stack = {
	userId: number,
	base: CFrame?, -- where the first tower stands (nil = not placed)
	folder: Folder,
	towers: { Tower },
	leaning: { [number]: boolean }, -- towers currently swaying
}

local stacks: { [number]: Stack } = {}
local root: Folder
local map: Instance
local context = nil

local function detail(body: BasePart, size: Vector3, offset: CFrame, color: Color3, shape: Enum.PartType?)
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = false
	p.Massless = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.CFrame = body.CFrame * offset
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = body
	weld.Part1 = p
	weld.Parent = p
	p.Parent = body
end

-- One chip. Its CFrame is the chip's centre with the cylinder axis (X) pointing up.
local function newPiece(value: number): BasePart
	local style = STYLE[value] or STYLE[1]
	local body = Instance.new("Part")
	body.Name = `Chip_{value}`
	body.Shape = Enum.PartType.Cylinder
	body.Size = Vector3.new(PIECE_H, PIECE_D, PIECE_D)
	body.Color = style.body
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = false
	body.CanTouch = false
	body.CastShadow = false
	-- Face inlay: a lighter disc that shows on the top chip of each tower.
	detail(
		body,
		Vector3.new(PIECE_H + 0.006, PIECE_D * 0.62, PIECE_D * 0.62),
		CFrame.identity,
		style.face,
		Enum.PartType.Cylinder
	)
	-- Six edge spots around the rim.
	for i = 0, 5 do
		local angle = i * math.pi / 3
		local r = PIECE_D / 2 - 0.02
		detail(
			body,
			Vector3.new(PIECE_H + 0.004, 0.08, 0.16),
			CFrame.Angles(angle, 0, 0) * CFrame.new(0, r, 0),
			style.spot
		)
	end
	return body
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

-- The chip's resting CFrame: tower t (1-based), level l (1-based). Towers stand in a
-- grid COLUMNS wide, rows running away from the base (towards the table centre / back).
local function slot(base: CFrame, tower: number, level: number): CFrame
	local col = (tower - 1) % COLUMNS
	local row = math.floor((tower - 1) / COLUMNS)
	return base
		* CFrame.new((col - (COLUMNS - 1) / 2) * TOWER_GAP, PIECE_H * (level - 0.5), -row * TOWER_GAP)
		* CFrame.Angles(0, 0, math.rad(90))
		* CFrame.Angles((tower * 0.7 + level * 1.3) % 6.28, 0, 0) -- chips never line up perfectly
end

local function clearStack(stack: Stack)
	stack.folder:ClearAllChildren()
	table.clear(stack.towers)
	table.clear(stack.leaning)
end

local function slideOff(piece: BasePart, animate: boolean)
	if not animate then
		piece:Destroy()
		return
	end
	local tween = TweenService:Create(
		piece,
		TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = piece.CFrame + Vector3.new(0, 1.2, 0) }
	)
	tween.Completed:Connect(function()
		piece:Destroy()
	end)
	tween:Play()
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
	local at = stack.base :: CFrame

	local wanted = ChipRules.towers(balance)
	local drops = 0
	for t = 1, math.max(#wanted, #stack.towers) do
		local want = wanted[t]
		local have = stack.towers[t]
		-- A different value in this place: the old chips go, the new ones come in.
		if have and (not want or want.value ~= have.value) then
			for _, piece in have.pieces do
				slideOff(piece, animate)
			end
			stack.towers[t] = nil
			stack.leaning[t] = nil
			have = nil
		end
		if want then
			if not have then
				have = { value = want.value, pieces = {} }
				stack.towers[t] = have
			end
			-- Spent: chips come off the top.
			while #have.pieces > want.count do
				slideOff(table.remove(have.pieces) :: BasePart, animate)
			end
			-- Earned: chips drop on.
			while #have.pieces < want.count do
				local level = #have.pieces + 1
				local piece = newPiece(want.value)
				local rest = slot(at, t, level)
				if animate and drops < MAX_DROPS then
					drops += 1
					piece.CFrame = rest + Vector3.new(0, 2.2, 0)
					piece.Parent = stack.folder
					TweenService
						:Create(
							piece,
							TweenInfo.new(
								0.3 + drops * 0.05,
								Enum.EasingStyle.Bounce,
								Enum.EasingDirection.Out
							),
							{ CFrame = rest }
						)
						:Play()
				else
					piece.CFrame = rest
					piece.Parent = stack.folder
				end
				table.insert(have.pieces, piece)
			end
		end
	end
	-- Drop empty places at the end so the list stays dense.
	for t = #stack.towers, 1, -1 do
		if stack.towers[t] == nil then
			table.remove(stack.towers, t)
		else
			break
		end
	end
end

local function track(player: Player)
	if stacks[player.UserId] then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = `Chips_{player.UserId}`
	folder.Parent = root
	local stack: Stack = { userId = player.UserId, base = nil, folder = folder, towers = {}, leaning = {} }
	stacks[player.UserId] = stack
	player:GetAttributeChangedSignal("HR_Chips"):Connect(function()
		render(stack, true)
	end)
	player:GetAttributeChangedSignal("HR_Spot"):Connect(function()
		task.defer(render, stack, false)
	end)
	render(stack, false)
end

-- Gentle sway on tall towers: each chip leans a little more the higher it is.
local function wobble(now: number)
	for _, stack in stacks do
		local base = stack.base
		if base then
			for t, tower in stack.towers do
				local pieces = tower.pieces
				local n = #pieces
				if n < WOBBLE_FROM and stack.leaning[t] then
					-- Back below the sway height: stand straight again.
					stack.leaning[t] = nil
					for level, piece in pieces do
						piece.CFrame = slot(base, t, level)
					end
				elseif n >= WOBBLE_FROM then
					stack.leaning[t] = true
					local amount = (n - WOBBLE_FROM + 1) / (ChipRules.TOWER_HEIGHT - WOBBLE_FROM + 1)
					local phase = now * 2.1 + t * 1.7 + stack.userId % 7
					local lean = math.sin(phase) * 0.05 * amount
					for level, piece in pieces do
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
