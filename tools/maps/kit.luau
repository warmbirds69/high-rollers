--!nonstrict
-- What the Yacht, Sky Jet and Rooftop maps share: part and mesh helpers, and the furniture that
-- must sit in the same place in every room (table, chairs, sofas, dealer's spot).
-- The structure a map must have is described at the top of tools/maps/gold-room.luau.
--
-- Moving things carry the tag HR_Motion and an HR_Motion attribute naming how they move; the
-- client's RoomMotion brings them to life.

local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local LoungeModels = require("./lounge-models")
local LoungeIds = require("./lounge-mesh-ids")
local RoomModels = require("./room-models")
local RoomIds = require("./room-mesh-ids")

local Instance = roblox.Instance
local Vector3 = roblox.Vector3
local CFrame = roblox.CFrame
local Color3 = roblox.Color3
local Enum = roblox.Enum

local PLASTIC, METAL = Enum.Material.SmoothPlastic, Enum.Material.Metal
local NEON, GLASS = Enum.Material.Neon, Enum.Material.Glass
-- Leather and Fabric show a huge grain on these meshes, so the upholstery is smooth.
local LEATHER = Enum.Material.SmoothPlastic

local Kit = {}

Kit.FLOOR_Y = 0.2
Kit.TABLE_TOP = Kit.FLOOR_Y + 3.3
local FLOOR_Y, TABLE_TOP = Kit.FLOOR_Y, Kit.TABLE_TOP

function Kit.hex(code: string)
	return Color3.fromRGB(
		tonumber(code:sub(2, 3), 16),
		tonumber(code:sub(4, 5), 16),
		tonumber(code:sub(6, 7), 16)
	)
end

function Kit.yaw(degrees: number)
	return CFrame.Angles(0, math.rad(degrees), 0)
end

-- Lune's CFrame.lookAt faces away from the target (opposite to Roblox), so build it by hand.
function Kit.lookAt(pos, target)
	local look = (target - pos).Unit
	local right = look:Cross(Vector3.new(0, 1, 0)).Unit
	local up = right:Cross(look)
	return CFrame.fromMatrix(pos, right, up, -look)
end

-- Point on a circle round the table. Angle 0 is the dealer's side (+Z), 180 the camera's (-Z).
function Kit.around(angleDeg: number, radius: number, y: number)
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a) * radius, y, math.cos(a) * radius)
end

function Kit.make(class, props, parent)
	local item = Instance.new(class)
	for key, value in props do
		item[key] = value
	end
	item.Parent = parent
	return item
end

function Kit.new(name: string)
	local room = {}
	local root = Instance.new("Model")
	root.Name = name
	root.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	root:SetAttribute("HR_EnvironmentId", name)
	room.root = root

	function room.folder(folderName: string, parent)
		local f = Instance.new("Folder")
		f.Name = folderName
		f.Parent = parent or root
		return f
	end
	local Structure = room.folder("Structure")
	local Decor = room.folder("Decor")
	local TableModel = room.folder("Table")
	local TableSeats = room.folder("TableSeats")
	local AudienceSpots = room.folder("AudienceSpots")
	local Markers = room.folder("Markers")
	room.Structure, room.Decor = Structure, Decor

	-- A decorative block (never touched, queried or collided with) unless `solid`.
	function room.block(partName: string, size, cframe, color, material, parent, solid: boolean?)
		local p = Instance.new("Part")
		p.Name = partName
		p.Anchored = true
		p.Size = size
		p.CFrame = cframe
		p.Color = color
		p.Material = material or PLASTIC
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = solid == true
		p.CanQuery = solid == true
		p.CanTouch = false
		p.CastShadow = false
		p.Parent = parent or Decor
		return p
	end
	local block = room.block

	-- A mesh from the lounge or room models. cframe places the model's own origin.
	function room.mesh(model: string, cframe, color, material, parent, options)
		local opts = options or {}
		local info = assert(RoomModels[model] or LoungeModels[model], `no model {model}`)
		local id = assert(RoomIds[model] or LoungeIds[model], `no mesh id for {model}`)
		local full = Vector3.new(info.size[1], info.size[2], info.size[3])
		local scale = opts.stretch or Vector3.one * (opts.scale or 1)
		local p = Instance.new("MeshPart")
		p.Name = opts.name or model
		p.MeshId = `rbxassetid://{id}`
		p.InitialSize = full
		p.Size = full * scale
		-- Roblox's importer turns every mesh half a turn about its own middle; turn it back.
		p.CFrame = cframe
			* CFrame.new(Vector3.new(info.centre[1], info.centre[2], info.centre[3]) * scale)
			* CFrame.Angles(0, math.pi, 0)
		p.CollisionFidelity = Enum.CollisionFidelity.Box
		p.RenderFidelity = Enum.RenderFidelity.Precise
		p.Color = color
		p.Material = material or PLASTIC
		p.Transparency = opts.transparency or 0
		p.Reflectance = opts.reflectance or 0
		p.DoubleSided = opts.doubleSided == true
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = opts.shadow == true
		p.Parent = parent or Decor
		return p
	end
	local mesh = room.mesh

	-- An upright cylinder of radius r and height h, its top at `top`.
	function room.drum(partName, r, h, top, color, material, parent, solid: boolean?)
		local p = block(
			partName,
			Vector3.new(h, r * 2, r * 2),
			CFrame.new(top.X, top.Y - h / 2, top.Z) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			material,
			parent,
			solid
		)
		p.Shape = Enum.PartType.Cylinder
		return p
	end
	local drum = room.drum

	-- A wide disc centred on the table, its top at height `top`.
	function room.disc(partName, r, h, top, color, material, parent)
		return mesh(
			"Disc",
			CFrame.new(0, top, 0),
			color,
			material,
			parent,
			{ stretch = Vector3.new(r / 10, h, r / 10), name = partName }
		)
	end
	local disc = room.disc

	function room.ball(partName, r, at, color, material, parent)
		local p = block(partName, Vector3.one * r * 2, CFrame.new(at), color, material, parent)
		p.Shape = Enum.PartType.Ball
		return p
	end

	function room.marker(markerName, cframe, size, parent)
		local p =
			block(markerName, size or Vector3.one, cframe, Color3.new(1, 1, 1), PLASTIC, parent or Markers)
		p.Transparency = 1
		return p
	end
	local marker = room.marker

	-- A light with no visible part.
	function room.lamp(lampName, class, at, props)
		local holder = marker(lampName, CFrame.new(at), Vector3.one * 0.4, Decor)
		if props.Shadows == nil then
			props.Shadows = false
		end
		Kit.make(class, props, holder)
		return holder
	end

	-- Marks something the client moves (RoomMotion). `settings` become attributes.
	function room.motion(item, kind: string, settings)
		item:AddTag("HR_Motion")
		item:SetAttribute("HR_Motion", kind)
		for key, value in settings or {} do
			item:SetAttribute(key, value)
		end
		return item
	end

	------------------------------------------------------------ table
	-- t holds the room's colours; see any of the three maps.
	function room.table(t)
		local frame = CFrame.new(0, TABLE_TOP, 0)
		mesh("TableRail", frame, t.rail, LEATHER, TableModel, { shadow = true })
		mesh("TableBrass", frame, t.trim, METAL, TableModel)
		mesh("TableApron", frame, t.apron, t.apronMaterial, TableModel)
		mesh("TableDrum", frame, t.drum, t.drumMaterial, TableModel)
		mesh("TableFoot", frame, t.trim, METAL, TableModel)
		-- What rays hit: cards and chips look for the table under them.
		drum("TableTop", 9.5, 0.5, Vector3.new(0, TABLE_TOP, 0), t.rail, PLASTIC, TableModel, true)
		disc("FeltEdge", 8.25, 0.02, TABLE_TOP + 0.015, t.line, t.lineMaterial, TableModel)
		disc("Felt", 8.14, 0.02, TABLE_TOP + 0.02, t.felt, PLASTIC, TableModel)
		disc("FeltRing", 5.88, 0.01, TABLE_TOP + 0.03, t.line, t.lineMaterial, TableModel)
		disc("FeltCentre", 5.8, 0.01, TABLE_TOP + 0.04, t.felt, PLASTIC, TableModel)
		local tray = CFrame.new(0, TABLE_TOP + 0.03, 0)
		mesh("TrayBody", tray, t.tray, PLASTIC, TableModel)
		mesh("TrayBrass", tray, t.trim, METAL, TableModel)
		mesh("TrayChipsPurple", tray, t.chips[1], PLASTIC, TableModel)
		mesh("TrayChipsBlack", tray, t.chips[2], PLASTIC, TableModel)
		mesh("TrayChipsGold", tray, t.chips[3], PLASTIC, TableModel)
		local at = Kit.around(0, 7.45, TABLE_TOP + 0.2)
		marker("ChipTray", Kit.lookAt(at, Vector3.new(0, at.Y, 0)), Vector3.new(4.4, 0.3, 1.2))
	end

	------------------------------------------------------------ seats
	-- The Seat itself is hidden in its cushion. `target` is what it faces.
	function room.seat(parent, seatName, at, target)
		local seat = Instance.new("Seat")
		seat.Name = seatName
		seat.Anchored = true
		seat.Size = Vector3.new(2.6, 0.5, 2.4)
		seat.CFrame = Kit.lookAt(at, Vector3.new(target.X, at.Y, target.Z))
		seat.Transparency = 1
		seat.CastShadow = false
		seat.TopSurface = Enum.SurfaceType.Smooth
		seat.BottomSurface = Enum.SurfaceType.Smooth
		seat.Disabled = false
		seat.Parent = parent
		return seat
	end

	-- 9 chairs, 36 degrees apart. Seat 5, opposite the dealer, is the host's.
	-- SeatStyles keeps every part named "Leg" under a shop chair.
	function room.chairs(t)
		for i = 1, 9 do
			local angle = 36 * i
			local host = i == 5
			local seat =
				room.seat(TableSeats, `Seat_{i}`, Kit.around(angle, 11.6, FLOOR_Y + 1.95), Vector3.zero)
			seat:SetAttribute("HR_Index", i)
			if host then
				seat:SetAttribute("HR_Host", true)
			end
			local kind = if host then "HostChair" else "Chair"
			local hide = if host then t.hostHide else t.hide
			local soft = if host then t.hostSoft else t.soft
			mesh(kind .. "Shell", seat.CFrame, hide, LEATHER, seat, { shadow = true })
			mesh(kind .. "Pads", seat.CFrame, soft, LEATHER, seat)
			mesh(kind .. "Trim", seat.CFrame, t.trim, METAL, seat)
			mesh("ChairCushion", seat.CFrame, soft, LEATHER, seat)
			mesh("ChairBase", seat.CFrame, t.trim, METAL, seat, { name = "Leg" })

			-- Card area on the felt in front of the seat, framed by four strips.
			local cardPos = Kit.around(angle, 6.9, TABLE_TOP + 0.045)
			local cardLook = Kit.lookAt(cardPos, Vector3.new(0, cardPos.Y, 0))
			marker(`CardArea_{i}`, cardLook, Vector3.new(2.2, 0.05, 1.4))
			for _, side in { -1, 1 } do
				for _, strip in
					{
						{ Vector3.new(2.2, 0.02, 0.05), Vector3.new(0, 0, side * 0.675) },
						{ Vector3.new(0.05, 0.02, 1.3), Vector3.new(side * 1.075, 0, 0) },
					}
				do
					block(
						"CardOutline",
						strip[1],
						cardLook * CFrame.new(strip[2]),
						t.line,
						t.lineMaterial,
						TableModel
					)
				end
			end
			if not host then
				room.drink(
					Kit.around(angle - 12.5, 8.95, TABLE_TOP + 0.05),
					t.drinks[i % #t.drinks + 1],
					i % 2 == 0
				)
			end
		end
	end

	function room.audienceSeat(index: number, row: number, at, target)
		local seat = room.seat(AudienceSpots, `Spot_{index}`, at, target)
		seat:SetAttribute("HR_Index", index)
		seat:SetAttribute("HR_Row", row)
		return seat
	end

	-- Two curved sofas on their steps, one section to a spot. `narrow` squeezes the back step.
	function room.sofas(t, narrow: number?)
		for _, step in { "StepFront", "StepBack" } do
			local stretch = Vector3.new(if step == "StepBack" then narrow or 1 else 1, 1, 1)
			mesh(step, CFrame.new(0, FLOOR_Y, 0), t.stone, t.stoneMaterial, Structure, {
				shadow = true,
				stretch = stretch,
			})
			mesh(step .. "Brass", CFrame.new(0, FLOOR_Y, 0), t.trim, METAL, Decor, { stretch = stretch })
			mesh(step .. "Glow", CFrame.new(0, FLOOR_Y, 0), t.glow, NEON, Decor, { stretch = stretch }):SetAttribute(
				"HR_Ambient",
				"Breathe"
			)
		end
		local spot = 0
		for row, spec in { { 19, FLOOR_Y + 2.38 }, { 23.5, FLOOR_Y + 3.48 } } do
			for k = 0, 7 do
				spot += 1
				local seat =
					room.audienceSeat(spot, row, Kit.around(-52.5 + k * 15, spec[1], spec[2]), Vector3.zero)
				mesh(`Sofa{row}Seat`, seat.CFrame, t.sofa, LEATHER, seat)
				mesh(`Sofa{row}Back`, seat.CFrame, t.sofaBack, LEATHER, seat, { shadow = true })
				mesh(`Sofa{row}Base`, seat.CFrame, t.sofaBase, PLASTIC, seat, { name = "Leg" })
				mesh(`Sofa{row}Foot`, seat.CFrame, t.trim, METAL, seat, { name = "Leg" })
			end
		end
	end

	------------------------------------------------------------ the dealer's side
	function room.dealer(t, console: boolean)
		local at = Kit.around(0, 10.6, FLOOR_Y)
		marker("DealerSpot", Kit.lookAt(at, Vector3.new(0, FLOOR_Y, 0)), Vector3.new(2, 0.2, 2))
		local up = CFrame.new(0, FLOOR_Y + 0.12, 0)
		mesh("DealerDais", up, t.stone, t.stoneMaterial, TableModel)
		mesh("DealerDaisGlow", up, t.glow, NEON, TableModel)
		-- What the dealer's feet find.
		local floor = block(
			"DealerFloor",
			Vector3.new(5, 0.3, 2.6),
			CFrame.new(0, FLOOR_Y + 0.29, 11.3),
			t.stone,
			PLASTIC,
			TableModel,
			true
		)
		floor.Transparency = 1
		if console then
			mesh("ConsoleBody", up, t.apron, t.apronMaterial, TableModel, { shadow = true })
			mesh("ConsoleTop", up, t.drum, t.drumMaterial, TableModel)
			mesh("ConsoleBrass", up, t.trim, METAL, TableModel)
			mesh("ConsoleGlow", up, t.glow, NEON, TableModel):SetAttribute("HR_Ambient", "Breathe")
		end
	end

	------------------------------------------------------------ small things
	function room.drink(at, color, tall: boolean?)
		if tall then
			mesh(
				"Tumbler",
				CFrame.new(at),
				Color3.fromRGB(230, 232, 240),
				GLASS,
				Decor,
				{ transparency = 0.55 }
			)
			drum("Drink", 0.17, 0.26, at + Vector3.new(0, 0.35, 0), color, PLASTIC, Decor)
		else
			mesh("Coupe", CFrame.new(at), Color3.fromRGB(230, 232, 240), GLASS, Decor, { transparency = 0.5 })
			drum("Drink", 0.235, 0.04, at + Vector3.new(0, 0.69, 0), color, PLASTIC, Decor)
		end
	end

	-- The house emblem standing at `cframe`, facing its -Z. 2 studs wide at scale 1.
	function room.emblem(model: string, cframe, scale: number, color, material, parent)
		return mesh(model, cframe, color, material, parent, { scale = scale })
	end

	-- A sign: a dark board facing its -Z. Returns a full-size Frame on it.
	function room.screen(screenName: string, size, cframe, pixels, brightness: number, color)
		local board = block(screenName, size, cframe, color, PLASTIC, Decor)
		local gui = Kit.make("SurfaceGui", {
			Name = "Screen",
			Face = Enum.NormalId.Front,
			LightInfluence = 0,
			Brightness = brightness,
			CanvasSize = pixels,
			SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
			MaxDistance = 400,
		}, board)
		local frame = Kit.make("Frame", {
			Name = "Page",
			Size = roblox.UDim2.fromScale(1, 1),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
		}, gui)
		return frame, board
	end

	function room.text(parent, text: string, color, position, size, name_: string?)
		return Kit.make("TextLabel", {
			Name = name_ or "Text",
			Text = text,
			TextColor3 = color,
			TextScaled = true,
			BackgroundTransparency = 1,
			AnchorPoint = roblox.Vector2.new(0.5, 0.5),
			Position = position,
			Size = size,
			FontFace = roblox.Font.new(
				"rbxasset://fonts/families/Montserrat.json",
				Enum.FontWeight.Heavy,
				Enum.FontStyle.Normal
			),
		}, parent)
	end

	------------------------------------------------------------ finish
	function room.camera(from, to)
		marker("RoomCamera", Kit.lookAt(from, to))
	end

	-- Writes the map. `detail` names small parts the client hides in potato mode.
	function room.save(spawnAt, detail: { string })
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "Spawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(4, 0.2, 4)
		spawn.CFrame = CFrame.new(spawnAt)
		spawn.Transparency = 1
		spawn.CastShadow = false
		spawn.Duration = 0
		spawn.Neutral = true
		spawn.Parent = root
		local hide = { Coupe = true, Tumbler = true, Drink = true }
		for _, item in detail do
			hide[item] = true
		end
		for _, item in Decor:GetDescendants() do
			if hide[item.Name] then
				item:SetAttribute("HR_Detail", true)
			end
		end
		fs.writeDir("assets/maps")
		fs.writeFile(`assets/maps/{name}.rbxm`, roblox.serializeModel({ root }))
		print(
			`wrote assets/maps/{name}.rbxm ({#TableSeats:GetChildren()} table seats, {#AudienceSpots:GetChildren()} audience spots, {#root:GetDescendants()} instances)`
		)
	end

	return room
end

-- Shorthand for a ParticleEmitter's fades: { {time, value}, ... }
function Kit.curve(points)
	local keys = {}
	for _, point in points do
		table.insert(keys, roblox.NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return roblox.NumberSequence.new(keys)
end

return Kit
