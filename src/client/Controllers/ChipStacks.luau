--!nonstrict
-- Everyone's Table Chips as real chip towers in the room (drawn locally by every client
-- from each player's HR_Chips attribute, so they cost the server nothing).
--   * At the table: on the felt in front of the seat (Markers/CardArea_<n>).
--   * In the audience: on the floor in front of the sofa, up to one row of towers.
-- The stack counts like real chips (ChipRules.towers): the balance in 1,000 / 500 / 100 /
-- 25 / 5 / 1 chips, largest first, each value in its own towers. Spending takes those
-- chips off (big chips are broken into change), so the stack always matches the balance.
-- New chips drop on, spent chips slide off, and tall towers sway.
-- Each chip is a chunky disc with square gold inserts that stand a little proud of the rim,
-- a gold ring and an inlay on its face; they are welded to the body so the chip moves as
-- one piece. A thin gap between chips keeps every chip in a tower readable.
-- Hover a pile with the mouse: it gets a gold outline and a tag with whose chips they
-- are and how many.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local RoomThemes = require(ReplicatedStorage.Shared.Config.RoomThemes)
local TableFx = require(script.Parent.TableFx)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local Sfx = require(script.Parent.Sfx)

local ChipStacks = {}

local PIECE_H = 0.14 -- height of one level in a tower
local BODY_H = 0.122 -- the chip itself; the rest is the gap to the next chip
local PIECE_D = 0.8
local TOWER_GAP = 0.92
local COLUMNS = 4
local WOBBLE_FROM = 8 -- chips; taller towers sway
local ANIMATE_WITHIN = 20 -- studs from the camera; towers further away stand still
local MAX_DROPS = 10 -- animate at most this many new chips at once

-- Chip looks. Your own Table Chips (every value) are the HIGH ROLLERS crown chip:
-- royal purple (it shifts slowly towards violet, like an animated skin), gold inserts and a
-- gold crown on the top chip of each tower. Value 0 is the match chip used inside table
-- games: black with fewer, wider gold inserts, so it never looks like your own chips.
type Look = {
	body: Color3,
	face: Color3,
	bars: number, -- gold bars through the chip; each one shows as two inserts on the rim
	barWidth: number,
	insert: Color3, -- the bars and the ring on the face
	shimmer: boolean?, -- colour drift + crown on top
	tones: { Color3 }?, -- the two colours it drifts between
	mark: Color3?, -- the room's emblem in this colour instead of the crown
}
-- Rooms can have their own colours and emblem for both (Config/RoomThemes).
local function styleOf(value: number): Look
	local theme = RoomThemes.current()
	local own = value ~= 0
	local chip = if own then theme.chips else theme.matchChips
	return {
		body = chip.body,
		face = chip.face,
		insert = chip.insert,
		bars = if own then 4 else 3,
		barWidth = if own then 0.13 else 0.22,
		shimmer = own,
		tones = chip.tones,
		mark = chip.mark,
	}
end
-- VIP: every chip solid gold, with paler inserts and a slow shine up the towers. Worn with
-- the Player attribute HR_ChipStyle; the size of the pile still shows the real balance.
local VIP_GOLD, VIP_GOLD_PALE = Color3.fromRGB(214, 146, 24), Color3.fromRGB(240, 180, 56)
local CHIP_STYLE_ATTRIBUTE = "HR_ChipStyle"
local WORN_STYLE: { [string]: Look } = {
	chips_vipgold = {
		body = VIP_GOLD,
		face = Color3.fromRGB(190, 122, 18),
		bars = 4,
		barWidth = 0.13,
		insert = Color3.fromRGB(255, 212, 104),
		shimmer = true,
		tones = { VIP_GOLD, VIP_GOLD_PALE },
	},
}

local function wornLook(userId: number): Look?
	local player = Players:GetPlayerByUserId(userId)
	local id = player and player:GetAttribute(CHIP_STYLE_ATTRIBUTE)
	return if type(id) == "string" then WORN_STYLE[id] else nil
end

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

local function detail(
	body: BasePart,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	shape: Enum.PartType?
): BasePart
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
	-- A Weld with a fixed offset, not a WeldConstraint: chips are moved before they are in the
	-- Workspace, where a WeldConstraint would leave the details behind at the origin.
	local weld = Instance.new("Weld")
	weld.Part0 = body
	weld.Part1 = p
	weld.C0 = offset
	weld.Parent = p
	p.Parent = body
	return p
end

-- The chip's face: a gold ring round an inlay, on both sides.
local function addFace(body: BasePart, look: Look)
	local ring = PIECE_D * 0.7
	local inlay = PIECE_D * 0.6
	local rim = detail(
		body,
		Vector3.new(BODY_H + 0.01, ring, ring),
		CFrame.identity,
		look.insert,
		Enum.PartType.Cylinder
	)
	rim.Name = "Rim"
	local face = detail(
		body,
		Vector3.new(BODY_H + 0.014, inlay, inlay),
		CFrame.identity,
		look.face,
		Enum.PartType.Cylinder
	)
	face.Name = "Inlay"
end

-- The crown is drawn from blocks: Roblox's fonts have no crown character.
local CROWN = {
	"#...#...#",
	"##.###.##",
	"#########",
	"#########",
	".........",
	"#########",
}

-- A gold crown on the inlay of a crown chip (cylinder axis X points up, so the top is the
-- Right face). Its shine sweeps across.
-- With `mark` it's the room's emblem in that colour.
local function crown(piece: BasePart, tint: Color3?)
	local inlay = piece:FindFirstChild("Inlay") or piece
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Crown"
	gui.Face = Enum.NormalId.Right
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 160
	gui.LightInfluence = 0.2
	if tint then
		local image = Instance.new("ImageLabel")
		image.Name = "Mark"
		image.BackgroundTransparency = 1
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Size = UDim2.fromScale(0.74, 0.74)
		image.Rotation = -90
		PlayingCard.emblem(image, tint)
		image.Parent = gui
		gui.Parent = inlay
		return
	end
	local mark = Instance.new("CanvasGroup") -- one group, so the shine sweeps over all blocks
	mark.Name = "Mark"
	mark.BackgroundTransparency = 1
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Position = UDim2.fromScale(0.5, 0.5)
	mark.Size = UDim2.fromScale(0.62, 0.62 * #CROWN / #CROWN[1])
	mark.Rotation = -90
	for row, line in CROWN do
		for first, run in string.gmatch(line, "()(#+)") do
			local pixels = Instance.new("Frame")
			pixels.BorderSizePixel = 0
			pixels.BackgroundColor3 = Color3.fromRGB(255, 206, 104)
			pixels.Position = UDim2.fromScale(((first :: any) - 1) / #line, (row - 1) / #CROWN)
			pixels.Size = UDim2.fromScale(#(run :: any) / #line, 1 / #CROWN)
			pixels.Parent = mark
		end
	end
	local gradient = Instance.new("UIGradient")
	gradient.Name = "Shine"
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(205, 205, 205)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(205, 205, 205)),
		ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(205, 205, 205)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(205, 205, 205)),
	})
	gradient.Rotation = 30
	gradient.Parent = mark
	mark.Parent = gui
	gui.Parent = inlay
end

-- Only the top chip of a tower shows its face, so only that one gets it (and the crown).
local function dressTop(tower: Tower, worn: Look?)
	local style = worn or styleOf(tower.value)
	for level, piece in tower.pieces do
		local face = piece:FindFirstChild("Inlay")
		if level == #tower.pieces then
			if not face then
				addFace(piece, style)
				if style.shimmer then
					crown(piece, style.mark)
				end
			end
		elseif face then
			face:Destroy()
			local rim = piece:FindFirstChild("Rim")
			if rim then
				rim:Destroy()
			end
		end
	end
end

-- One chip. Its CFrame is the chip's centre with the cylinder axis (X) pointing up. A `bare`
-- chip has no face (chips inside a tower).
local function newPiece(value: number, bare: boolean?, worn: Look?): BasePart
	local style = worn or styleOf(value)
	local body = Instance.new("Part")
	body.Name = `Chip_{value}`
	body.Shape = Enum.PartType.Cylinder
	body.Size = Vector3.new(BODY_H, PIECE_D, PIECE_D)
	body.Color = style.body
	body.Material = Enum.Material.SmoothPlastic
	if style.shimmer then
		body:SetAttribute("HR_Shimmer", true)
	end
	body.Anchored = true
	body.CanCollide = false
	body.CanQuery = true -- so the mouse can find the pile (it never collides)
	body.CanTouch = false
	body.CastShadow = false
	-- Bars straight through the chip: their square ends are the inserts on the rim.
	for i = 0, style.bars - 1 do
		detail(
			body,
			Vector3.new(BODY_H + 0.006, PIECE_D + 0.03, style.barWidth),
			CFrame.Angles(i * math.pi / style.bars, 0, 0),
			style.insert
		)
	end
	if not bare then
		addFace(body, style)
	end
	return body
end

-- Where a user's towers stand: CFrame on the surface, X along the row of towers.
-- The second value is how many towers fit there.
local function baseFor(userId: number): (CFrame?, number)
	if not context then
		return nil, 0
	end
	local player = Players:GetPlayerByUserId(userId)
	local spot = player and Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	if not spot then
		return nil, 0
	end
	if spot.kind == "table" then
		local markers = map:FindFirstChild("Markers")
		local area = markers and markers:FindFirstChild(`CardArea_{spot.index}`)
		if area and area:IsA("BasePart") then
			-- On the felt just inside the card area (towers fill towards the centre).
			return area.CFrame * CFrame.new(0, area.Size.Y / 2, -(area.Size.Z / 2 + 0.55)), math.huge
		end
		return nil, 0
	end
	local chair = context.audienceSpots[spot.index]
	if not chair then
		return nil, 0
	end
	-- On the step in front of the sofa, between two spots: there is room for one row.
	return chair.CFrame * CFrame.new(2.5, -1.78, -1.95), COLUMNS
end

-- The chip's resting CFrame: tower t (1-based), level l (1-based). Towers stand in a
-- grid COLUMNS wide, rows running away from the base (towards the table centre / back).
local function slot(base: CFrame, tower: number, level: number): CFrame
	local col = (tower - 1) % COLUMNS
	local row = math.floor((tower - 1) / COLUMNS)
	return base
		* CFrame.new((col - (COLUMNS - 1) / 2) * TOWER_GAP, PIECE_H * (level - 0.5), -row * TOWER_GAP)
		* CFrame.Angles(0, 0, math.rad(90))
		-- Inserts line up into stripes, with a slight hand-stacked twist. Fully random turns read
		-- as gold and purple noise from across the table.
		* CFrame.Angles(tower * 0.7 + math.sin(level * 2.4 + tower) * 0.05, 0, 0)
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
	local base, room = baseFor(stack.userId)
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
	while #wanted > room do
		table.remove(wanted)
	end
	local drops = 0
	local worn = wornLook(stack.userId)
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
				local piece = newPiece(want.value, true, worn)
				local rest = slot(at, t, level)
				if animate and drops < MAX_DROPS then
					drops += 1
					piece.CFrame = rest + Vector3.new(0, 2.2, 0)
					piece.Parent = stack.folder
					-- Each chip clicks onto the stack as it lands.
					task.delay(0.12 + drops * 0.03, function()
						Sfx.play("chipTick", { at = rest.Position })
					end)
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
			dressTop(have, worn)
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
	player:GetAttributeChangedSignal(CHIP_STYLE_ATTRIBUTE):Connect(function()
		clearStack(stack) -- the same chips in their new look
		render(stack, false)
	end)
	render(stack, false)
end

-- The crown chips' "skin": colour drifts purple <-> violet up the tower and the shine
-- sweeps across the crown on its top chip.
local function shimmer(now: number, tower: Tower, t: number, userId: number)
	local pieces = tower.pieces
	local n = #pieces
	local worn = wornLook(userId)
	local tones = if worn then worn.tones else RoomThemes.current().chips.tones
	if not tones then
		return
	end
	local from, to = tones[1], tones[2]
	for level, piece in pieces do
		if piece:GetAttribute("HR_Shimmer") then
			local f = 0.5 + 0.5 * math.sin(now * 1.4 + level * 0.4 + t * 0.9 + userId % 5)
			piece.Color = from:Lerp(to, f)
		end
	end
	local top = pieces[n]
	local gui = top and top:FindFirstChild("Crown", true)
	local shine = gui and gui:FindFirstChild("Shine", true)
	if shine then
		(shine :: UIGradient).Offset = Vector2.new(((now * 0.6 + t * 0.3) % 2) - 1, 0)
	end
end

-- Gentle sway on tall towers: each chip leans a little more the higher it is.
local function wobble(now: number)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, stack in stacks do
		local base = stack.base
		-- Too small to notice from the wide room view, where it would cost the most.
		if base and (base.Position - eye).Magnitude < ANIMATE_WITHIN then
			for t, tower in stack.towers do
				shimmer(now, tower, t, stack.userId)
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

local isAway = false

-- Something heavy landed on the table: every tower hops, higher chips a little higher.
function ChipStacks.jolt()
	for _, stack in stacks do
		for _, tower in stack.towers do
			for level, piece in tower.pieces do
				TableFx.hop(piece, 0.7 + level * 0.12)
			end
		end
	end
end

-- Clears the table for a game that needs all of it (true): every tower slides off towards
-- its owner and out of sight. false: they drop back where they were.
function ChipStacks.setAway(away: boolean)
	local parts = root
	if not parts or isAway == away then
		return
	end
	isAway = away
	if not away then
		parts.Parent = workspace
		for _, stack in stacks do
			render(stack, false)
		end
		ChipStacks.jolt()
		return
	end
	for _, stack in stacks do
		local base = stack.base
		if base then
			local off = -base.LookVector * 2.2 - Vector3.new(0, 3.2, 0)
			for _, tower in stack.towers do
				for _, piece in tower.pieces do
					TweenService:Create(
						piece,
						TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
						{ CFrame = piece.CFrame + off }
					):Play()
				end
			end
		end
	end
	task.delay(0.5, function()
		if isAway then
			parts.Parent = nil
		end
	end)
end

---------------------------------------------------------------- hover

local hoverOutline: Highlight? = nil
local hoverTag: BillboardGui? = nil
local hoverLabel: TextLabel? = nil
local hovered: Stack? = nil
local hoveredExtra: Instance? = nil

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
	hoveredExtra = nil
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

-- Other chip piles (match chips in table games) can be hovered the same way:
-- ChipStacks.addHover(folder, resolve) where resolve(part) -> (model, topPart, text)?
type Extra = { folder: Instance, resolve: (BasePart) -> (Instance?, BasePart?, string?) }
local extras: { Extra } = {}

local function stackAt(screen: Vector2): (Stack?, BasePart?)
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = camera:ViewportPointToRay(screen.X, screen.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local include: { Instance } = { root }
	for _, extra in extras do
		table.insert(include, extra.folder)
	end
	params.FilterDescendantsInstances = include
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 300, params)
	if not hit then
		return nil
	end
	for _, stack in stacks do
		if hit.Instance:IsDescendantOf(stack.folder) then
			return stack
		end
	end
	return nil, hit.Instance
end

-- Shows the hover look on another pile (or hides it).
local function showExtra(part: BasePart?): boolean
	hoverParts()
	local outline = hoverOutline :: Highlight
	local tag = hoverTag :: BillboardGui
	local label = hoverLabel :: TextLabel
	for _, extra in extras do
		if part and part:IsDescendantOf(extra.folder) then
			local model, top, text = extra.resolve(part)
			if model and top and text then
				hoveredExtra = model
				label.Text = text
				outline.Adornee = model
				outline.Enabled = true
				tag.Adornee = top
				tag.Enabled = true
				return true
			end
		end
	end
	if hoveredExtra then
		hoveredExtra = nil
		outline.Enabled = false
		tag.Enabled = false
	end
	return false
end

function ChipStacks.addHover(folder: Instance, resolve: (BasePart) -> (Instance?, BasePart?, string?))
	table.insert(extras, { folder = folder, resolve = resolve })
end

-- Points at a table chip pile, at another pile, or at nothing, which puts the tag away.
local function pointAt(stack: Stack?, other: BasePart?)
	if not stack and showExtra(other) then
		hovered = nil
	else
		showHover(stack)
	end
end

local function watchHover()
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then
			return
		end
		-- GetMouseLocation is in viewport space (it includes the top bar inset), which is
		-- what ViewportPointToRay expects; input.Position is not.
		local stack, other = nil, nil
		if not processed then
			stack, other = stackAt(UserInputService:GetMouseLocation())
		end
		if stack ~= hovered or (stack == nil and hovered == nil) then
			pointAt(stack, other)
		end
	end)
	-- Click or tap a pile to see it too (touch screens have no hover), and tap anywhere
	-- else, buttons included, to put the tag away.
	UserInputService.InputBegan:Connect(function(input, processed)
		if
			input.UserInputType ~= Enum.UserInputType.MouseButton1
			and input.UserInputType ~= Enum.UserInputType.Touch
		then
			return
		end
		if processed then
			pointAt(nil, nil)
			return
		end
		local at = if input.UserInputType == Enum.UserInputType.Touch
			then Vector2.new(input.Position.X, input.Position.Y) + game:GetService("GuiService"):GetGuiInset()
			else UserInputService:GetMouseLocation()
		pointAt(stackAt(at))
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

-- The map changed: stand every pile where its owner's place is now.
function ChipStacks.refit()
	for _, stack in stacks do
		clearStack(stack)
		render(stack, false)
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

-- One real-looking chip of `value` (also used by the table games).
ChipStacks.newPiece = newPiece

return ChipStacks
