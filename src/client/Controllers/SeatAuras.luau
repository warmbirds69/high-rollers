--!strict
-- Shop auras: effects around the seat of everyone who wears one (Player attribute HR_Aura),
-- at the table or in the audience, drawn by every client. Nothing shows while standing.
--   aura_fire      flames lick up round the back of the chair, with embers and a flicker
--   aura_galaxy    comets, planets and stars orbit the seat over a turning spiral of stars
--   aura_fart      now and then: a silent puff of green smoke (Shared/Room/PuffTimes)
--   aura_vipgold   a glint runs along the chair's edge, sparkles, and polished gold light
--
-- Rules every aura keeps: nothing passes between a face and the camera (the front stays below
-- the chest, the tall part is behind the head), seats in front of the room camera stay under
-- the SightLines limit, and an aura right in front of a close-up camera is put away.
-- Potato mode: fewer particles, no lights, no floor spiral.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local PuffTimes = require(ReplicatedStorage.Shared.Room.PuffTimes)
local GraphicsController = require(script.Parent.GraphicsController)
local SeatFx = require(script.Parent.SeatFx)
local SeatStyles = require(script.Parent.SeatStyles)

local SeatAuras = {}

local POTATO_RATE = 0.4 -- particles in potato mode, compared with normal

type Step = (now: number, dt: number) -> ()
type Site = {
	player: Player,
	folder: Folder,
	seat: BasePart,
	frame: CFrame, -- the seat's
	floor: number, -- floor height in the seat frame (negative)
	top: number, -- top of the chair in the seat frame
	limit: number, -- nothing solid above this (SightLines), in the seat frame
	narrow: boolean, -- sofa spots stand closer together than table seats
	potato: boolean,
	rate: number, -- multiplier for particle rates
}
type Builder = (site: Site) -> (Step?, (() -> ())?) -- called every frame; called when removed

type Shown = {
	id: string,
	seat: BasePart,
	potato: boolean,
	folder: Folder,
	step: Step?,
	stop: (() -> ())?,
	frame: CFrame, -- box behind the seat that must not fill a close-up
	half: Vector3,
}

local shown: { [number]: Shown } = {}
local root: Folder

-- A point on the curve round the back of a chair. 0 = straight behind, +-90 = beside it.
local function behind(degrees: number, y: number, out: number?): Vector3
	local a = math.rad(degrees)
	local extra = out or 0
	return Vector3.new((2.45 + extra) * math.sin(a), y, (2.1 + extra) * math.cos(a))
end

---------------------------------------------------------------- fire

local FLAME = SeatFx.colors(
	Color3.fromRGB(255, 214, 110),
	Color3.fromRGB(255, 132, 34),
	Color3.fromRGB(226, 52, 16),
	Color3.fromRGB(90, 16, 8)
)
local FLAME_CORE = SeatFx.colors(Color3.fromRGB(255, 246, 200), Color3.fromRGB(255, 188, 70))

local BUILDERS: { [string]: Builder } = {}

BUILDERS.aura_fire = function(site)
	local base = SeatFx.holder(site.folder, site.frame)

	local function flame(at: Vector3, size: number, speed: number)
		local spot = SeatFx.attachment(base, CFrame.new(at))
		local wide = 1.8 * size
		SeatFx.emitter(spot, {
			Name = "Flame",
			Texture = SeatFx.FIRE,
			Color = FLAME,
			LightEmission = 0.85,
			Size = SeatFx.curve({ { 0, wide * 0.8 }, { 0.25, wide }, { 1, wide * 0.12 } }),
			Transparency = SeatFx.curve({ { 0, 0.7 }, { 0.15, 0.08 }, { 0.6, 0.25 }, { 1, 1 } }),
			Lifetime = NumberRange.new(0.45, 0.85),
			Speed = NumberRange.new(speed * 0.8, speed),
			SpreadAngle = Vector2.new(9, 9),
			Rotation = NumberRange.new(-14, 14),
			RotSpeed = NumberRange.new(-50, 50),
			Rate = 16 * site.rate,
		})
		SeatFx.emitter(spot, {
			Name = "Core",
			Texture = SeatFx.FIRE,
			Color = FLAME_CORE,
			LightEmission = 0.85,
			ZOffset = 0.05,
			Size = SeatFx.curve({ { 0, wide * 0.45 }, { 0.25, wide * 0.58 }, { 1, 0.08 } }),
			Transparency = SeatFx.curve({ { 0, 0.7 }, { 0.2, 0.2 }, { 1, 1 } }),
			Lifetime = NumberRange.new(0.3, 0.5),
			Speed = NumberRange.new(speed * 0.8, speed),
			SpreadAngle = Vector2.new(6, 6),
			Rotation = NumberRange.new(-10, 10),
			Rate = 8 * site.rate,
		})
	end

	-- A low ring on the floor round the back, tallest straight behind.
	for i = -3, 3 do
		local tall = 1 - math.abs(i) * 0.12
		flame(behind(i * 25, site.floor + 0.3, 0.15), tall, 3.6 * tall)
	end
	-- Tongues over the edge of the backrest, so the fire frames the player from the front too.
	-- Tall thrones keep the small fire at chair height.
	local rim = math.min(site.top, 4.2, site.limit - 0.6)
	for i = -2, 2 do
		local tall = 1 - math.abs(i) * 0.13
		flame(behind(i * 24, rim - 0.1 - math.abs(i) * 0.42), 0.95 * tall, 2.8 * tall)
	end

	local back = SeatFx.holder(
		site.folder,
		site.frame * CFrame.new(0, (site.floor + rim) / 2, 2.2),
		Vector3.new(4, rim - site.floor, 0.5)
	)
	SeatFx.emitter(back, {
		Name = "Embers",
		Texture = SeatFx.SPARKLE,
		Color = SeatFx.colors(Color3.fromRGB(255, 220, 130), Color3.fromRGB(255, 96, 24)),
		LightEmission = 1,
		Size = SeatFx.curve({ { 0, 0.14 }, { 0.7, 0.09 }, { 1, 0 } }),
		Lifetime = NumberRange.new(1.1, 2),
		Speed = NumberRange.new(1.2, 2.4),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(22, 22),
		Acceleration = Vector3.new(0, 0.8, 0),
		Drag = 0.6,
		Rate = 9 * site.rate,
	})
	if site.potato then
		return nil
	end
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 132, 52)
	light.Range = 10
	light.Shadows = false
	light.Parent = SeatFx.attachment(base, CFrame.new(0, 0.4, 2.8))
	local seed = site.player.UserId % 97
	return function(now)
		light.Brightness = 1.5 + 0.7 * math.noise(now * 5, seed)
	end
end

---------------------------------------------------------------- galaxy

local VIOLET = Color3.fromRGB(150, 96, 255)
local BLUE = Color3.fromRGB(84, 150, 255)
local PINK = Color3.fromRGB(255, 120, 214)
local STAR = Color3.fromRGB(235, 232, 255)

-- Fixes a decoration to a part that is moved by its CFrame.
local function fixTo(body: BasePart, p: BasePart, offset: CFrame)
	p.Anchored = false
	p.Massless = true
	local weld = Instance.new("Weld")
	weld.Part0 = body
	weld.Part1 = p
	weld.C0 = offset
	weld.Parent = p
end

BUILDERS.aura_galaxy = function(site)
	local width = if site.narrow then 2.4 else 2.95
	-- The orbit is tilted: low past the knees, up over the edge of the backrest behind the head.
	local high = math.min(math.max(site.top, 2.7) + 0.55, 4.6, site.limit)
	local low = -0.7
	local function orbit(angle: number, grow: number): CFrame
		local c = math.cos(angle)
		return site.frame
			* CFrame.new(
				width * grow * math.sin(angle),
				(high + low) / 2 + (high - low) / 2 * c,
				0.4 + 2.5 * grow * c
			)
	end

	-- Comets: each leaves a glowing cloud and stars behind, which together draw the ring.
	local comets = {}
	for i, color in { VIOLET, BLUE, PINK } do
		local head = SeatFx.part(
			site.folder,
			Vector3.one * 0.13,
			orbit(0, 1),
			STAR,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		local tail = Instance.new("Trail")
		tail.Attachment0 = SeatFx.attachment(head, CFrame.new(0, 0.06, 0))
		tail.Attachment1 = SeatFx.attachment(head, CFrame.new(0, -0.06, 0))
		tail.Color = SeatFx.colors(STAR, color, color)
		tail.Transparency = SeatFx.curve({ { 0, 0.1 }, { 0.4, 0.5 }, { 1, 1 } })
		tail.WidthScale = SeatFx.curve({ { 0, 1 }, { 1, 0.1 } })
		tail.Lifetime = 1.3
		tail.LightEmission = 1
		tail.LightInfluence = 0
		tail.FaceCamera = true
		tail.MinLength = 0.05
		tail.Parent = head
		SeatFx.emitter(head, {
			Name = "Cloud",
			Texture = SeatFx.SMOKE,
			Color = SeatFx.colors(color:Lerp(STAR, 0.35), color, color:Lerp(Color3.new(0, 0, 0.2), 0.5)),
			LightEmission = 0.6,
			Size = SeatFx.curve({ { 0, 0.35 }, { 0.3, 0.75 }, { 1, 1.25 } }),
			Transparency = SeatFx.curve({ { 0, 0.7 }, { 0.3, 0.64 }, { 1, 1 } }),
			Lifetime = NumberRange.new(1.5, 2.1),
			Speed = NumberRange.new(0.02, 0.12),
			SpreadAngle = Vector2.new(180, 180),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-25, 25),
			Rate = 14 * site.rate,
		})
		SeatFx.emitter(head, {
			Name = "Stars",
			Texture = SeatFx.SPARKLE,
			Color = SeatFx.colors(STAR, color),
			LightEmission = 1,
			ZOffset = 0.3,
			Size = SeatFx.curve({ { 0, 0 }, { 0.2, 0.32 }, { 0.5, 0.12 }, { 0.75, 0.28 }, { 1, 0 } }),
			Lifetime = NumberRange.new(1.8, 3.4),
			Speed = NumberRange.new(0.05, 0.3),
			SpreadAngle = Vector2.new(180, 180),
			RotSpeed = NumberRange.new(-60, 60),
			Rate = 13 * site.rate,
		})
		table.insert(comets, { part = head, phase = i * math.pi * 2 / 3 })
	end

	-- Planets on slower orbits; the gold one has a ring.
	local planets = {}
	for _, spec in
		{
			{
				size = 0.6,
				color = Color3.fromRGB(236, 176, 88),
				speed = 0.55,
				phase = 0.4,
				grow = 1.0,
				ring = true,
			},
			{ size = 0.42, color = Color3.fromRGB(98, 150, 246), speed = 0.8, phase = 2.6, grow = 0.95 },
			{ size = 0.32, color = Color3.fromRGB(228, 112, 188), speed = 1.0, phase = 4.5, grow = 1.05 },
		} :: { any }
	do
		local ball = SeatFx.part(
			site.folder,
			Vector3.one * spec.size,
			orbit(spec.phase, spec.grow),
			spec.color,
			Enum.Material.SmoothPlastic,
			Enum.PartType.Ball
		)
		if spec.ring then
			local band = SeatFx.part(
				ball,
				Vector3.new(0.02, spec.size * 1.9, spec.size * 1.9),
				ball.CFrame,
				Color3.fromRGB(214, 170, 110),
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder
			)
			band.Transparency = 0.2
			fixTo(ball, band, CFrame.Angles(0, 0, math.rad(68)))
		end
		table.insert(planets, { part = ball, spec = spec })
	end

	-- A piece of night sky behind the backrest: violet and blue haze with stars in it.
	local base = SeatFx.holder(site.folder, site.frame)
	for i = -2, 2 do
		local y = high - 0.7 - math.abs(i) * 0.85
		local spot = SeatFx.attachment(base, CFrame.new(behind(i * 30, y, 0.3)))
		SeatFx.emitter(spot, {
			Name = "Nebula",
			Texture = SeatFx.SMOKE,
			Color = if i % 2 == 0
				then SeatFx.colors(VIOLET, Color3.fromRGB(96, 50, 220))
				else SeatFx.colors(BLUE, Color3.fromRGB(84, 60, 220)),
			LightEmission = 0.8,
			Size = SeatFx.curve({ { 0, 1.3 }, { 1, 2.5 } }),
			Transparency = SeatFx.curve({ { 0, 1 }, { 0.35, 0.55 }, { 1, 1 } }),
			Lifetime = NumberRange.new(2.2, 3.4),
			Speed = NumberRange.new(0.1, 0.35),
			SpreadAngle = Vector2.new(60, 60),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-18, 18),
			Rate = 3.2 * site.rate,
		})
	end
	local sky = SeatFx.holder(
		site.folder,
		site.frame * CFrame.new(0, high - 0.5, 2.6),
		Vector3.new(width * 1.7, 2, 0.6)
	)
	SeatFx.emitter(sky, {
		Name = "Sky",
		Texture = SeatFx.SPARKLE,
		Color = SeatFx.colors(STAR, Color3.fromRGB(196, 180, 255)),
		LightEmission = 1,
		ZOffset = 0.4,
		Size = SeatFx.curve({ { 0, 0 }, { 0.3, 0.3 }, { 0.5, 0.12 }, { 0.7, 0.3 }, { 1, 0 } }),
		Lifetime = NumberRange.new(1.5, 3),
		Speed = NumberRange.new(0, 0.08),
		Rate = 12 * site.rate,
	})

	-- A spiral of stars turning on the floor round the chair.
	local disc: Part? = nil
	local floorAt = site.frame * CFrame.new(0, site.floor + 0.07, 0)
	if not site.potato then
		local hub = SeatFx.holder(site.folder, floorAt)
		local reach = if site.narrow then 2.2 else 3.2
		for arm = 0, 1 do
			for i = 0, 13 do
				local t = i / 13
				local a = arm * math.pi + t * 3.8
				local r = 1.5 + (reach - 1.5) * t
				local size = 0.2 - 0.1 * t
				local dot = SeatFx.part(
					hub,
					Vector3.new(0.03, size, size),
					floorAt,
					STAR:Lerp(if arm == 0 then VIOLET else BLUE, 0.25 + 0.75 * t),
					Enum.Material.Neon,
					Enum.PartType.Cylinder
				)
				dot.Transparency = 0.05 + 0.45 * t
				fixTo(
					hub,
					dot,
					CFrame.new(r * math.sin(a), 0, r * math.cos(a)) * CFrame.Angles(0, 0, math.rad(90))
				)
			end
		end
		disc = hub
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(136, 104, 255)
		light.Range = 9
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = SeatFx.attachment(base, CFrame.new(0, 1.2, 2.9))
	end

	local offset = site.player.UserId % 60
	return function(now)
		local t = now + offset
		for _, comet in comets do
			comet.part.CFrame = orbit(t * 1.15 + comet.phase, 1)
		end
		for _, planet in planets do
			local spec = planet.spec
			planet.part.CFrame = orbit(t * spec.speed + spec.phase, spec.grow)
				* CFrame.Angles(0.3, t * 0.7, 0)
		end
		if disc then
			disc.CFrame = floorAt * CFrame.Angles(0, t * 0.35, 0)
		end
	end
end

---------------------------------------------------------------- fart

local GREEN =
	SeatFx.colors(Color3.fromRGB(150, 214, 60), Color3.fromRGB(104, 172, 44), Color3.fromRGB(70, 118, 40))

BUILDERS.aura_fart = function(site)
	-- Out from under the back of the seat, low enough to stay off every face.
	local vent = SeatFx.holder(site.folder, site.frame * CFrame.new(0, -0.15, 1.5))
	local out = SeatFx.attachment(vent, CFrame.lookAt(Vector3.zero, Vector3.new(0, 0.25, 1)))
	local cloud = SeatFx.emitter(out, {
		Name = "Cloud",
		Texture = SeatFx.SMOKE,
		Color = GREEN,
		LightEmission = 0.15,
		LightInfluence = 0.35,
		Size = SeatFx.curve({ { 0, 0.4 }, { 0.2, 1.5 }, { 1, 2.6 } }),
		Transparency = SeatFx.curve({ { 0, 0.35 }, { 0.3, 0.45 }, { 0.7, 0.75 }, { 1, 1 } }),
		Lifetime = NumberRange.new(1.8, 3),
		Speed = NumberRange.new(2.5, 5.5),
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.new(60, 28),
		Drag = 3.2,
		Acceleration = Vector3.new(0, 0.45, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-50, 50),
		Rate = 0,
	})
	-- Curls on both sides of the chair, so it shows from the front as well.
	local curls = {}
	for _, side in { -1, 1 } do
		local at = SeatFx.attachment(
			vent,
			CFrame.lookAt(Vector3.new(side * 1.5, 0, -0.6), Vector3.new(side * 6, 1, 0))
		)
		table.insert(
			curls,
			SeatFx.emitter(at, {
				Name = "Curl",
				Texture = SeatFx.SMOKE,
				Color = GREEN,
				LightEmission = 0.2,
				LightInfluence = 0.35,
				Size = SeatFx.curve({ { 0, 0.3 }, { 0.3, 0.95 }, { 1, 1.7 } }),
				Transparency = SeatFx.curve({ { 0, 0.4 }, { 0.4, 0.55 }, { 1, 1 } }),
				Lifetime = NumberRange.new(1.4, 2.3),
				Speed = NumberRange.new(2, 3.6),
				EmissionDirection = Enum.NormalId.Front,
				SpreadAngle = Vector2.new(18, 18),
				Drag = 2.6,
				Acceleration = Vector3.new(0, 0.5, 0),
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-60, 60),
				Rate = 0,
			})
		)
	end

	local function puff(share: number)
		if not site.folder:IsDescendantOf(Workspace) then
			return -- put away for a close-up, or already gone
		end
		local amount = share * (if site.potato then 0.6 else 1)
		cloud:Emit(math.ceil(16 * amount))
		for _, curl in curls do
			curl:Emit(math.ceil(5 * amount))
		end
	end

	-- One right after it is put on (so you see what you bought), then at random moments.
	local due = Workspace:GetServerTimeNow() + 1.2
	return function()
		local now = Workspace:GetServerTimeNow()
		if now < due then
			return
		end
		due = PuffTimes.next(site.player.UserId, now)
		-- A little one, then the rest.
		puff(0.3)
		task.delay(0.22, puff, 1)
		task.delay(0.6, puff, 0.35)
	end
end

---------------------------------------------------------------- VIP gold

local GOLD = Color3.fromRGB(255, 206, 96)
local GOLD_PALE = Color3.fromRGB(255, 240, 200)
local SWEEP = 1.3 -- seconds for the glint to cross the chair
local SWEEP_EVERY = 3.4

BUILDERS.aura_vipgold = function(site)
	-- The chair's own parts get a polish; it is taken off again with the aura.
	local polished: { [BasePart]: number } = {}
	if not site.potato then
		for _, part in SeatStyles.chairParts(site.player, site.seat) do
			if part.Material ~= Enum.Material.Neon then
				polished[part] = part.Reflectance
				part.Reflectance = math.max(part.Reflectance, 0.22)
			end
		end
	end

	local rim = math.min(site.top, 5)
	-- Star glints all over the backrest.
	local back =
		SeatFx.holder(site.folder, site.frame * CFrame.new(0, rim / 2, 1.55), Vector3.new(3.9, rim, 1.1))
	SeatFx.emitter(back, {
		Name = "Glints",
		Texture = SeatFx.SPARKLE,
		Color = SeatFx.colors(GOLD_PALE, GOLD),
		LightEmission = 1,
		ZOffset = 0.6,
		Size = SeatFx.curve({ { 0, 0 }, { 0.4, 0.5 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.45, 0.8),
		Speed = NumberRange.new(0, 0.05),
		RotSpeed = NumberRange.new(-70, 70),
		Rate = 8 * site.rate,
	})
	-- Slow gold dust rising off the floor behind the chair.
	local ground = SeatFx.holder(
		site.folder,
		site.frame * CFrame.new(0, site.floor + 0.1, 1.7),
		Vector3.new(4.4, 0.1, 1.6)
	)
	SeatFx.emitter(ground, {
		Name = "Dust",
		Texture = SeatFx.SPARKLE,
		Color = SeatFx.colors(GOLD),
		LightEmission = 1,
		Size = SeatFx.curve({ { 0, 0 }, { 0.3, 0.13 }, { 1, 0 } }),
		Lifetime = NumberRange.new(2, 3.2),
		Speed = NumberRange.new(0.6, 1.1),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(12, 12),
		Rate = 7 * site.rate,
	})
	-- The glint that runs along the edge from arm to arm.
	local glint = SeatFx.part(
		site.folder,
		Vector3.one * 0.12,
		site.frame,
		GOLD_PALE,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	glint.Transparency = 1
	local tail = Instance.new("Trail")
	tail.Attachment0 = SeatFx.attachment(glint, CFrame.new(0, 0.12, 0))
	tail.Attachment1 = SeatFx.attachment(glint, CFrame.new(0, -0.12, 0))
	tail.Color = SeatFx.colors(GOLD_PALE, GOLD)
	tail.Transparency = SeatFx.curve({ { 0, 0.1 }, { 1, 1 } })
	tail.WidthScale = SeatFx.curve({ { 0, 1 }, { 1, 0 } })
	tail.Lifetime = 0.45
	tail.LightEmission = 1
	tail.LightInfluence = 0
	tail.FaceCamera = true
	tail.Enabled = false
	tail.Parent = glint
	local star = SeatFx.emitter(glint, {
		Name = "Star",
		Texture = SeatFx.SPARKLE,
		Color = SeatFx.colors(GOLD_PALE),
		LightEmission = 1,
		ZOffset = 0.5,
		LockedToPart = true,
		Size = SeatFx.curve({ { 0, 0.5 }, { 0.5, 1.1 }, { 1, 0.3 } }),
		Lifetime = NumberRange.new(0.12, 0.2),
		Speed = NumberRange.new(0, 0),
		Rate = 22,
		Enabled = false,
	})
	-- Real light sliding over the metal with it: this is what makes the chair look polished.
	local light: PointLight? = nil
	if not site.potato then
		local lamp = Instance.new("PointLight")
		lamp.Color = Color3.fromRGB(255, 214, 130)
		lamp.Range = 8
		lamp.Shadows = false
		lamp.Parent = glint
		light = lamp
	end

	local offset = site.player.UserId % 10 * 0.3
	return function(now)
		local t = (now + offset) % SWEEP_EVERY
		local running = t < SWEEP
		local p = math.clamp(t / SWEEP, 0, 1)
		p = p * p * (3 - 2 * p)
		if running then
			local a = -82 + 164 * p
			-- Follows the edge: low at the arms, highest behind the head.
			local y = 1 + (rim - 0.9) * math.cos(math.rad(a)) ^ 0.7
			glint.CFrame = site.frame * CFrame.new(behind(a, y, -0.1))
		end
		if tail.Enabled ~= running then
			tail.Enabled = running
			star.Enabled = running
		end
		if light then
			light.Brightness = 0.8 + (if running then 2 * math.sin(math.pi * p) else 0)
		end
	end, function()
		for part, was in polished do
			part.Reflectance = was
		end
	end
end

---------------------------------------------------------------- showing

local function clear(userId: number)
	local entry = shown[userId]
	if entry then
		shown[userId] = nil
		if entry.stop then
			entry.stop()
		end
		entry.folder:Destroy()
	end
end

local function refresh(player: Player)
	local userId = player.UserId
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.aura))
	local builder = item and BUILDERS[item.id]
	local seat = SeatFx.seatOf(player)
	local potato = GraphicsController.isPotato()
	local entry = shown[userId]
	if entry and item and entry.id == item.id and entry.seat == seat and entry.potato == potato then
		return
	end
	clear(userId)
	if not (item and builder and seat) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = `{item.id}_{userId}`
	local top = SeatStyles.topOf(player, seat)
	local site: Site = {
		player = player,
		folder = folder,
		seat = seat,
		frame = seat.CFrame,
		floor = SeatFx.floorOf(seat) - seat.Position.Y,
		top = top,
		limit = SeatStyles.limitAt(seat),
		narrow = seat.Parent ~= nil and seat.Parent.Name == "AudienceSpots",
		potato = potato,
		rate = if potato then POTATO_RATE else 1,
	}
	local step, stop = builder(site)
	folder.Parent = root
	shown[userId] = {
		id = item.id,
		seat = seat,
		potato = potato,
		folder = folder,
		step = step,
		stop = stop,
		frame = seat.CFrame * CFrame.new(0, 1.2, 1.9),
		half = Vector3.new(2.6, 3.2, 1.1),
	}
end

local function update(dt: number)
	local now = os.clock()
	for _, entry in shown do
		local away = SeatStyles.inTheWay(entry.frame, entry.half)
		if away ~= (entry.folder.Parent == nil) then
			entry.folder.Parent = if away then nil else root
		end
		if entry.step then
			entry.step(now, dt)
		end
	end
end

local function track(player: Player)
	for _, attribute in { SessionShop.ATTRIBUTE.aura, "HR_Spot" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			refresh(player)
		end)
	end
	refresh(player)
end

-- The map changed: fit every aura to its seat's new place and chair.
function SeatAuras.refit()
	for _, player in Players:GetPlayers() do
		if shown[player.UserId] then
			clear(player.UserId)
			refresh(player)
		end
	end
end

-- Room only: call once the seats are known (after SeatStyles.start).
function SeatAuras.start()
	root = Instance.new("Folder")
	root.Name = "HR_SeatAuras"
	root.Parent = Workspace
	Players.PlayerAdded:Connect(track)
	for _, player in Players:GetPlayers() do
		task.spawn(track, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		clear(player.UserId)
	end)
	-- A different chair has a different height.
	SeatStyles.Changed:Connect(function(player)
		local entry = shown[player.UserId]
		if entry and entry.id ~= "aura_fart" then
			clear(player.UserId)
			refresh(player)
		end
	end)
	Players.LocalPlayer:GetAttributeChangedSignal("HR_PotatoMode"):Connect(function()
		for _, player in Players:GetPlayers() do
			refresh(player)
		end
	end)
	RunService:BindToRenderStep("HR_SeatAuras", Enum.RenderPriority.Camera.Value + 3, update)
end

return SeatAuras
