--!nonstrict
-- Chip-shop seats (Config/SessionShop category "seat"), drawn by every client from each
-- player's HR_SeatStyle attribute at the seat they sit in (HR_Spot): table or audience.
-- The map's own chair (everything but its legs) is hidden on this screen only
-- (LocalTransparencyModifier) and a chair built from parts is put in its place. The
-- gold legs stay. Nothing collides, so seating works exactly as before.
--
-- No chair may block the room: a tall back is built lower on the seats between the room
-- camera and the table (SightLines), and in close-up shots a chair in the way fades out.
--
-- Seat frame: -Z faces the table, +Z is the backrest side, the cushion top is at +0.3.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local SightLines = require(ReplicatedStorage.Shared.Room.SightLines)

local SeatStyles = {}

local GOLD = Color3.fromRGB(212, 175, 55)
local GOLD_SOFT = Color3.fromRGB(241, 210, 122)
local PURPLE = Color3.fromRGB(90, 46, 154)
local PURPLE_DEEP = Color3.fromRGB(58, 30, 104)
local LEATHER = Color3.fromRGB(24, 22, 28)

-- The view a chair must leave clear (studs, around the middle of the table).
local TABLE = { radius = 9, ring = 12.4, top = 3.5 }
local BACK_Z = 1.3 -- how far behind the seat the backrest stands
local LOWEST_BACK = 3.75 -- never lower than the map's own host chair, above the seat
-- A chair fades when it stands within this distance of the front of the camera.
local FADE_REACH = 5.5
local FADE_MARGIN = Vector3.new(0.8, 0.4, 0.4)
local FADE_SPEED = 10

type Shown = {
	seat: BasePart,
	model: Model,
	hidden: { BasePart },
	parts: { BasePart },
	frame: CFrame, -- the box around the backrest
	half: Vector3,
	fade: number,
}

local shown: { [number]: Shown } = {}
local context = nil
local root: Folder
local roomView: BasePart? = nil -- the map's RoomCamera marker

---------------------------------------------------------------- building blocks

local function part(
	model: Model,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.Color = color
	p.Material = material
	if shape then
		p.Shape = shape
	end
	p.CFrame = cf
	p.Parent = model
	return p
end

local function cushion(
	model: Model,
	cf: CFrame,
	width: number,
	depth: number,
	color: Color3,
	material: Enum.Material
)
	return part(model, cf, Vector3.new(width, 0.7, depth), color, material)
end

-- Upright backrest, its front face just behind the cushion.
local function backrest(
	model: Model,
	cf: CFrame,
	width: number,
	height: number,
	depth: number,
	z: number,
	color: Color3,
	material: Enum.Material
)
	return part(
		model,
		cf * CFrame.new(0, 0.3 + height / 2, z),
		Vector3.new(width, height, depth),
		color,
		material
	)
end

local function armrests(
	model: Model,
	cf: CFrame,
	x: number,
	length: number,
	color: Color3,
	material: Enum.Material
)
	for _, side in { -1, 1 } do
		part(model, cf * CFrame.new(side * x, 0.85, 0.1), Vector3.new(0.4, 0.35, length), color, material)
		part(
			model,
			cf * CFrame.new(side * x, 0.5, -length / 2 + 0.3),
			Vector3.new(0.35, 0.7, 0.35),
			color,
			material
		)
	end
end

---------------------------------------------------------------- the four seats

local BUILDERS = {}

-- Deep purple velvet with a row of gold studs around the back.
BUILDERS.seat_velvet = function(model: Model, cf: CFrame, limit: number)
	cushion(model, cf, 2.8, 2.6, PURPLE, Enum.Material.Fabric)
	local height = math.min(3.6, limit - 0.55)
	backrest(model, cf, 2.8, height, 0.6, 1.25, PURPLE, Enum.Material.Fabric)
	part(
		model,
		cf * CFrame.new(0, 0.3 + height + 0.1, 1.25),
		Vector3.new(2.95, 0.22, 0.7),
		GOLD,
		Enum.Material.Metal
	)
	-- Studs along the top and both sides of the back's front face.
	for i = 0, 6 do
		local x = -1.2 + i * 0.4
		part(
			model,
			cf * CFrame.new(x, 0.3 + height - 0.2, 0.93),
			Vector3.one * 0.16,
			GOLD_SOFT,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
	end
	for i = 0, 6 do
		local y = 0.6 + i * (height - 0.9) / 6
		for _, side in { -1, 1 } do
			part(
				model,
				cf * CFrame.new(side * 1.25, y, 0.93),
				Vector3.one * 0.16,
				GOLD_SOFT,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
	end
	armrests(model, cf, 1.5, 2.2, PURPLE_DEEP, Enum.Material.Fabric)
end

-- Wide black leather wingback with a glowing gold edge.
BUILDERS.seat_vip = function(model: Model, cf: CFrame, limit: number)
	cushion(model, cf, 3.3, 2.8, LEATHER, Enum.Material.Leather)
	local height = math.min(4.2, limit - 0.4)
	backrest(model, cf, 3.3, height, 0.7, 1.3, LEATHER, Enum.Material.Leather)
	-- Wings at head height, angled forward.
	for _, side in { -1, 1 } do
		part(
			model,
			cf * CFrame.new(side * 1.5, 0.3 + height - 1.2, 0.8) * CFrame.Angles(0, side * math.rad(-20), 0),
			Vector3.new(0.4, 2.2, 1.2),
			LEATHER,
			Enum.Material.Leather
		)
	end
	armrests(model, cf, 1.7, 2.5, LEATHER, Enum.Material.Leather)
	-- Gold neon outline of the back.
	local glow = Enum.Material.Neon
	part(model, cf * CFrame.new(0, 0.3 + height + 0.04, 0.93), Vector3.new(3.4, 0.08, 0.08), GOLD, glow)
	for _, side in { -1, 1 } do
		part(
			model,
			cf * CFrame.new(side * 1.68, 0.3 + height / 2, 0.93),
			Vector3.new(0.08, height, 0.08),
			GOLD,
			glow
		)
	end
	part(model, cf * CFrame.new(0, 0.38, -1.42), Vector3.new(3.3, 0.08, 0.08), GOLD, glow)
end

local function throne(model: Model, cf: CFrame, width: number, height: number)
	cushion(model, cf, width - 0.2, 2.8, PURPLE, Enum.Material.Fabric)
	-- Gold frame with a purple panel inset on the front.
	backrest(model, cf, width, height, 0.5, 1.3, GOLD, Enum.Material.Metal)
	part(
		model,
		cf * CFrame.new(0, 0.3 + height / 2, 1.03),
		Vector3.new(width - 0.7, height - 0.8, 0.08),
		PURPLE,
		Enum.Material.Fabric
	)
	-- Finials on the top corners.
	for _, side in { -1, 1 } do
		part(
			model,
			cf * CFrame.new(side * (width / 2 - 0.1), 0.3 + height + 0.25, 1.3),
			Vector3.one * 0.55,
			GOLD_SOFT,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
	end
	armrests(model, cf, width / 2 + 0.05, 2.6, GOLD, Enum.Material.Metal)
	-- A gold base plate under the cushion.
	part(model, cf * CFrame.new(0, -0.45, 0.1), Vector3.new(width, 0.2, 3), GOLD, Enum.Material.Metal)
end

-- Tall gold throne with a purple cushion.
BUILDERS.seat_goldthrone = function(model: Model, cf: CFrame, limit: number)
	local height = math.min(5.6, limit - 1.2)
	throne(model, cf, 3.2, height)
	part(
		model,
		cf * CFrame.new(0, 0.3 + height + 0.4, 1.3),
		Vector3.one * 1.0,
		GOLD,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
end

-- Towering throne with a crown crest and its own spotlight.
BUILDERS.seat_royal = function(model: Model, cf: CFrame, limit: number)
	-- On a limited seat the crown is a little smaller too, so the back keeps its height.
	local crown = if limit < 0.3 + 7.4 + 2 then 0.7 else 1
	local width, height = 3.6, math.min(7.4, limit - 0.3 - 1.95 * crown)
	throne(model, cf, width, height)
	local top = 0.3 + height
	-- Crown: a band, five points with pearls, a purple jewel at the front.
	part(
		model,
		cf * CFrame.new(0, top + 0.3 * crown, 1.3),
		Vector3.new(2.4, 0.5, 0.5) * crown,
		GOLD_SOFT,
		Enum.Material.Metal
	)
	for i = -2, 2 do
		local tall = if i == 0 then 1.2 else 0.8
		part(
			model,
			cf * CFrame.new(i * 0.55 * crown, top + (0.55 + tall / 2) * crown, 1.3),
			Vector3.new(0.22, tall, 0.22) * crown,
			GOLD_SOFT,
			Enum.Material.Metal
		)
		part(
			model,
			cf * CFrame.new(i * 0.55 * crown, top + (0.6 + tall) * crown, 1.3),
			Vector3.one * 0.3 * crown,
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
	end
	local jewel = part(
		model,
		cf * CFrame.new(0, top + 0.3 * crown, 1.02),
		Vector3.one * 0.38 * crown,
		Color3.fromRGB(160, 110, 255),
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	local glow = Instance.new("PointLight")
	glow.Color = jewel.Color
	glow.Range = 5
	glow.Brightness = 1.5
	glow.Parent = jewel
	-- A soft warm spotlight from above.
	local lamp = part(
		model,
		cf * CFrame.new(0, 14, -0.4),
		Vector3.new(0.5, 0.5, 0.5),
		GOLD_SOFT,
		Enum.Material.SmoothPlastic
	)
	lamp.Transparency = 1
	lamp.CastShadow = false
	local light = Instance.new("SpotLight")
	light.Face = Enum.NormalId.Bottom
	light.Angle = 32
	light.Range = 20
	light.Brightness = 4
	light.Color = Color3.fromRGB(255, 226, 170)
	light.Shadows = true
	light.Parent = lamp
end

---------------------------------------------------------------- showing

local function setHidden(parts: { BasePart }, hidden: boolean)
	for _, p in parts do
		p.LocalTransparencyModifier = if hidden then 1 else 0
	end
end

local function clear(userId: number)
	local entry = shown[userId]
	if entry then
		shown[userId] = nil
		entry.model:Destroy()
		setHidden(entry.hidden, false)
	end
end

local function seatOf(player: Player): BasePart?
	local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	if not spot or not context then
		return nil
	end
	local list = if spot.kind == "table" then context.tableSeats else context.audienceSpots
	return list[spot.index]
end

-- How high above the seat a chair may reach there (math.huge when it can't be in the way).
local function limitAt(seat: BasePart): number
	local view = roomView
	if not view then
		return math.huge
	end
	local limit = math.huge
	for _, x in { -1.8, 0, 1.8 } do
		local at = (seat.CFrame * CFrame.new(x, 0, BACK_Z)).Position
		local eye = view.Position
		local y = SightLines.maxHeight({ x = eye.X, y = eye.Y, z = eye.Z }, { x = at.X, z = at.Z }, TABLE)
		if y then
			limit = math.min(limit, y - seat.Position.Y)
		end
	end
	return math.max(limit, LOWEST_BACK)
end

-- Does the line from `from` to `to` pass through a box around `frame`?
local function crosses(frame: CFrame, half: Vector3, from: Vector3, to: Vector3): boolean
	local a = frame:PointToObjectSpace(from)
	local d = frame:PointToObjectSpace(to) - a
	local first, last = 0, 1
	for _, axis in { "X", "Y", "Z" } do
		local start, step, size = (a :: any)[axis], (d :: any)[axis], (half :: any)[axis]
		if math.abs(step) < 1e-6 then
			if math.abs(start) > size then
				return false
			end
		else
			local t1, t2 = (-size - start) / step, (size - start) / step
			first = math.max(first, math.min(t1, t2))
			last = math.min(last, math.max(t1, t2))
			if first > last then
				return false
			end
		end
	end
	return true
end

-- Close-ups put the camera between the seats: a chair right in front of it fades away.
local function fadeChairs(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local from = camera.CFrame.Position
	local to = from + camera.CFrame.LookVector * FADE_REACH
	for _, entry in shown do
		local goal = if crosses(entry.frame, entry.half, from, to) then 1 else 0
		if entry.fade ~= goal then
			local fade = entry.fade + (goal - entry.fade) * (1 - math.exp(-dt * FADE_SPEED))
			entry.fade = if math.abs(goal - fade) < 0.02 then goal else fade
			for _, p in entry.parts do
				p.LocalTransparencyModifier = entry.fade
			end
		end
	end
end

local function refresh(player: Player)
	local userId = player.UserId
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.seat))
	local seat = seatOf(player)
	local build = item and BUILDERS[item.id]
	local entry = shown[userId]
	if entry and entry.seat == seat and entry.model.Name == (item and item.id or "") then
		return -- nothing changed
	end
	clear(userId)
	if not (build and seat) then
		return
	end
	-- Someone else's styled chair may still be drawn on this seat (moves are quick).
	for otherId, other in shown do
		if other.seat == seat then
			clear(otherId)
		end
	end
	local hidden = { seat }
	for _, p in seat:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Leg" then
			table.insert(hidden, p)
		end
	end
	local model = Instance.new("Model")
	model.Name = item.id
	local limit = limitAt(seat)
	build(model, seat.CFrame, limit)
	model.Parent = root
	setHidden(hidden, true)
	local parts = {}
	local top = 0
	for _, p in model:GetChildren() do
		if p:IsA("BasePart") and p.Transparency < 1 then
			table.insert(parts, p)
			top = math.max(top, p.Position.Y + p.Size.Y / 2 - seat.Position.Y)
		end
	end
	shown[userId] = {
		seat = seat,
		model = model,
		hidden = hidden,
		parts = parts,
		frame = seat.CFrame * CFrame.new(0, top / 2, BACK_Z),
		half = Vector3.new(1.8, top / 2, 0.4) + FADE_MARGIN,
		fade = 0,
	}
end

local function track(player: Player)
	for _, attribute in { SessionShop.ATTRIBUTE.seat, "HR_Spot" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			refresh(player)
		end)
	end
	refresh(player)
end

function SeatStyles.start(roomContext, cameraMarker: BasePart)
	context = roomContext
	root = Instance.new("Folder")
	root.Name = "HR_SeatStyles"
	root.Parent = workspace
	roomView = cameraMarker
	RunService:BindToRenderStep("HR_SeatFade", Enum.RenderPriority.Camera.Value + 2, fadeChairs)
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		task.spawn(track, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		clear(player.UserId)
	end)
end

return SeatStyles
