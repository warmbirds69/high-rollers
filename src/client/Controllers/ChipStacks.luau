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
-- Hover a pile with the mouse: it gets a gold outline and a tag with whose chips they
-- are and how many.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)

local ChipStacks = {}

local PIECE_H = 0.14
local PIECE_D = 0.8
local TOWER_GAP = 0.92
local COLUMNS = 4
local WOBBLE_FROM = 14 -- chips; taller towers sway
local MAX_DROPS = 10 -- animate at most this many new chips at once

-- Chip colours by value: body, face inlay, edge spots. Your own Table Chips are all
-- gold (ayds): the value only changes the edge spots and the shade. Value 0 is the red
-- match chip used inside table games, so it never looks like your own chips.
local GOLD_BODY = Color3.fromRGB(212, 175, 55)
local GOLD_FACE = Color3.fromRGB(241, 216, 140)
local STYLE: { [number]: { body: Color3, face: Color3, spot: Color3 } } = {
	[1000] = { body = GOLD_BODY, face = GOLD_FACE, spot = Color3.fromRGB(24, 22, 28) },
	[500] = { body = GOLD_BODY, face = GOLD_FACE, spot = Color3.fromRGB(123, 79, 224) },
	[100] = { body = Color3.fromRGB(196, 158, 44), face = GOLD_FACE, spot = Color3.fromRGB(24, 22, 28) },
	[25] = { body = Color3.fromRGB(196, 158, 44), face = GOLD_FACE, spot = Color3.fromRGB(245, 242, 236) },
	[5] = { body = Color3.fromRGB(222, 188, 76), face = GOLD_FACE, spot = Color3.fromRGB(245, 242, 236) },
	[1] = { body = Color3.fromRGB(230, 204, 110), face = Color3.fromRGB(250, 236, 180), spot = GOLD_BODY },
	[0] = {
		body = Color3.fromRGB(184, 26, 40),
		face = Color3.fromRGB(230, 88, 98),
		spot = Color3.fromRGB(245, 242, 236),
	},
}

type Tower = { value: number, pieces: { BasePart } }

type Stack = {
	userId: number,
	base: CFrame?, -- where the first tower stands (nil = not placed)
	folder: Model, -- a Model so the hover outline (Highlight) can wrap the whole pile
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
	body.CanQuery = true -- so the mouse can find the pile (it never collides)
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
	local folder = Instance.new("Model")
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

---------------------------------------------------------------- hover

local hoverOutline: Highlight? = nil
local hoverTag: BillboardGui? = nil
local hoverLabel: TextLabel? = nil
local hovered: Stack? = nil

local function hoverParts()
	if hoverOutline then
		return
	end
	local outline = Instance.new("Highlight")
	outline.Name = "HR_ChipHover"
	outline.FillTransparency = 0.85
	outline.FillColor = Color3.fromRGB(241, 210, 122)
	outline.OutlineColor = Color3.fromRGB(212, 175, 55)
	outline.DepthMode = Enum.HighlightDepthMode.Occluded
	outline.Enabled = false
	outline.Parent = root
	hoverOutline = outline

	local tag = Instance.new("BillboardGui")
	tag.Name = "HR_ChipTag"
	tag.Size = UDim2.fromOffset(220, 46)
	tag.StudsOffsetWorldSpace = Vector3.new(0, 1.4, 0)
	tag.AlwaysOnTop = true
	tag.LightInfluence = 0
	tag.Enabled = false
	local label = Instance.new("TextLabel")
	label.BackgroundColor3 = Color3.fromRGB(23, 21, 27)
	label.BackgroundTransparency = 0.1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 15
	label.TextColor3 = Color3.fromRGB(241, 210, 122)
	label.TextWrapped = true
	label.Parent = tag
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(212, 175, 55)
	stroke.Transparency = 0.4
	stroke.Parent = label
	tag.Parent = root
	hoverTag = tag
	hoverLabel = label
end

local function topPiece(stack: Stack): BasePart?
	local best: BasePart? = nil
	for _, tower in stack.towers do
		local piece = tower.pieces[#tower.pieces]
		if piece and (not best or piece.Position.Y > best.Position.Y) then
			best = piece
		end
	end
	return best
end

local function showHover(stack: Stack?)
	hoverParts()
	local outline = hoverOutline :: Highlight
	local tag = hoverTag :: BillboardGui
	local label = hoverLabel :: TextLabel
	hovered = stack
	local top = stack and topPiece(stack)
	if not stack or not top then
		outline.Enabled = false
		tag.Enabled = false
		return
	end
	local player = Players:GetPlayerByUserId(stack.userId)
	local balance = player and player:GetAttribute("HR_Chips")
	local name = if player then player.DisplayName else "Someone"
	local whose = if player == Players.LocalPlayer then "Your chips" else `{name}'s chips`
	label.Text = `{whose}\n{ChipRules.format(if type(balance) == "number" then balance else 0)}`
	outline.Adornee = stack.folder
	outline.Enabled = true
	tag.Adornee = top
	tag.Enabled = true
end

local function stackAt(screen: Vector2): Stack?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { root }
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if not hit then
		return nil
	end
	for _, stack in stacks do
		if hit.Instance:IsDescendantOf(stack.folder) then
			return stack
		end
	end
	return nil
end

local function watchHover()
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		-- GetMouseLocation is in viewport space (it includes the top bar inset), which is
		-- what ViewportPointToRay expects; input.Position is not.
		local stack = if processed then nil else stackAt(UserInputService:GetMouseLocation())
		if stack ~= hovered then
			showHover(stack)
		end
	end)
	-- Keep the tag's number and position fresh while hovering.
	task.spawn(function()
		while true do
			task.wait(0.25)
			if hovered then
				showHover(if stacks[hovered.userId] == hovered then hovered else nil)
			end
		end
	end)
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
	watchHover()
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 1 / 30 then
			accumulator = 0
			wobble(os.clock())
		end
	end)
end

-- One real-looking chip of `value` (also used for Called Bluff life chips).
ChipStacks.newPiece = newPiece

return ChipStacks
