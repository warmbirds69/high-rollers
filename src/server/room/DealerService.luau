--!strict
-- The dealer: a real R15 character (Humanoid + Animator) standing at Markers/DealerSpot
-- behind the table, dressed for the room (LOOKS). The server only builds and
-- places him; every client animates him in code (Controllers/DealerController) from the
-- same seed and the same server clock, so all players see the same moves.
--
-- He never collides, can't be clicked and has no name or health bar, so he never gets
-- in the way of players or the table.

local AssetService = game:GetService("AssetService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local Log = require(game:GetService("ReplicatedStorage").Shared.Util.Log)
local RoomStateService = require(script.Parent.RoomStateService)

local DealerService = {}

-- Who deals in each room (Config/Environments id).
type Look = {
	outfit: { number }, -- catalog ids to wear
	body: number?, -- bundle: head and body parts
	skin: Color3,
	height: number,
	width: number,
}
local LOOKS: { [string]: Look } = {
	-- ayds 2026-12-24: Pinstripe Suit 1.0, Neoclassic Male body, Brown Comma Hair Swoop.
	GoldRoom = {
		outfit = { 12847660432, 107282930892007 },
		body = 238419272971162,
		skin = Color3.fromRGB(190, 136, 100), -- reads as natural under the dealer's spotlight
		height = 1.08, -- a touch taller than a player, to stand out behind the table
		width = 1.04,
	},
	-- The hostess: white blazer over a teal top, a flower in her hair, gold hoops.
	Yacht = {
		outfit = { 99257381128171, 17347771626, 109276474994959, 15258306023, 129396341374319, 13694638343 },
		body = 948,
		skin = Color3.fromRGB(214, 160, 122),
		height = 1.04,
		width = 0.94,
	},
	-- The captain: navy uniform with gold stripes, a cap with wings, a beard.
	SkyJet = {
		outfit = { 92059842391933, 12661094102, 90217374955580 },
		body = 238419272971162,
		skin = Color3.fromRGB(206, 152, 116),
		height = 1.08,
		width = 1.04,
	},
	-- Bomber jacket over a white T-shirt, spiky hair, shades, headphones round the neck.
	Rooftop = {
		outfit = { 78999687426370, 95300681432256, 9039225499, 13832918624, 136626647870160, 16266640100 },
		body = 238419272971162,
		skin = Color3.fromRGB(198, 146, 108),
		height = 1.08,
		width = 1.02,
	},
}

local DJ: Look = {
	outfit = { 95300681432256, 13325757135, 15597960489, 15021963330 },
	body = 238419272971162,
	skin = Color3.fromRGB(122, 80, 58),
	height = 1.05,
	width = 1,
}
local DJ_DANCE = "rbxassetid://507776043" -- Roblox's own R15 dance

-- Asset type id -> how it goes on a HumanoidDescription.
local FIELD: { [number]: string } = {
	[2] = "GraphicTShirt",
	[11] = "Shirt",
	[12] = "Pants",
	[17] = "Head",
	[18] = "Face",
	[27] = "Torso",
	[28] = "RightArm",
	[29] = "LeftArm",
	[30] = "LeftLeg",
	[31] = "RightLeg",
	[79] = "Head", -- dynamic head
	[78] = "MoodAnimation",
}
local ACCESSORY: { [number]: Enum.AccessoryType } = {
	[8] = Enum.AccessoryType.Hat,
	[41] = Enum.AccessoryType.Hair,
	[42] = Enum.AccessoryType.Face,
	[43] = Enum.AccessoryType.Neck,
	[44] = Enum.AccessoryType.Shoulder,
	[45] = Enum.AccessoryType.Front,
	[46] = Enum.AccessoryType.Back,
	[47] = Enum.AccessoryType.Waist,
}
local LAYERED: { [number]: Enum.AccessoryType } = {
	[64] = Enum.AccessoryType.TShirt,
	[65] = Enum.AccessoryType.Shirt,
	[66] = Enum.AccessoryType.Pants,
	[67] = Enum.AccessoryType.Jacket,
	[68] = Enum.AccessoryType.Sweater,
	[69] = Enum.AccessoryType.Shorts,
	[70] = Enum.AccessoryType.LeftShoe,
	[71] = Enum.AccessoryType.RightShoe,
	[72] = Enum.AccessoryType.DressSkirt,
}

-- Types we already know, so the outfit never depends on a lookup that can fail
-- (GetProductInfo is rate limited, and the AI players' bundle looks up at the same time).
-- (Checked on the Roblox catalog 2026-12-24.)
local KNOWN_TYPE: { [number]: number } = {
	[107282930892007] = 41, -- Brown Comma Hair Swoop Men: hair
	[12847660432] = 67, -- Pinstripe Suit 1.0: layered jacket
	[102999848468145] = 79, -- Neoclassic Male - Dynamic Head
	[14618207727] = 78, -- Default Mood
	[54116290] = 27, -- Mr. Robot Torso
	[54116338] = 28, -- Mr. Robot Right Arm
	[54116373] = 29, -- Mr. Robot Left Arm
	[54116394] = 30, -- Mr. Robot Left Leg
	[54116432] = 31, -- Mr. Robot Right Leg
	[10725626210] = 79, -- Woman Face - Head
	[10725638029] = 78, -- Woman Face - Mood
	[99257381128171] = 65, -- 2000s Teal V neck top: layered shirt
	[17347771626] = 66, -- Formal Business Pants White
	[109276474994959] = 67, -- White Blazer (Open)
	[15258306023] = 42, -- Cheap Wavy Hair (Brown): sold as a face accessory
	[129396341374319] = 8, -- Tropical Hibiscus Hair Flower White Pink
	[13694638343] = 8, -- Gold Hoop Earrings
	[92059842391933] = 67, -- Plane Pilot Outfit: jacket and trousers in one
	[12661094102] = 8, -- Airline Captain Hat
	[90217374955580] = 42, -- Brown Beard
	[78999687426370] = 64, -- White T-Shirt
	[95300681432256] = 66, -- Black Jeans
	[9039225499] = 67, -- Bomber Jacket - Black
	[13832918624] = 42, -- Black Spiky Hair
	[136626647870160] = 42, -- Aviator Sunglasses
	[16266640100] = 43, -- Headphones (Neck)
	[13325757135] = 67, -- Pink Hoodie
	[15597960489] = 42, -- Black Popular Messy Boy Hair
	[15021963330] = 8, -- Chromatic Dj Widow Headphones - Purple
}
-- Bundle contents (same check), so the looks never depend on a lookup either.
local KNOWN_BUNDLE: { [number]: { number } } = {
	[238419272971162] = { 102999848468145, 14618207727 }, -- Neoclassic Male (a head bundle)
	[948] = { 10725626210, 10725638029 }, -- Woman Face (Roblox, a head bundle)
	[279] = { 54116290, 54116338, 54116373, 54116394, 54116432 }, -- Mr. Robot
}
local typeCache: { [number]: number } = {}

local function typeOf(assetId: number): number?
	local known = KNOWN_TYPE[assetId] or typeCache[assetId]
	if known then
		return known
	end
	for attempt = 1, 4 do
		local ok, info =
			pcall(MarketplaceService.GetProductInfo, MarketplaceService, assetId, Enum.InfoType.Asset)
		if ok and type(info) == "table" and type(info.AssetTypeId) == "number" then
			typeCache[assetId] = info.AssetTypeId
			return info.AssetTypeId
		end
		task.wait(attempt)
	end
	Log.warn("Dealer", `couldn't look up asset {assetId}`)
	return nil
end

-- A HumanoidDescription wearing `outfit` asset ids plus everything in `bundleId`
-- (Mr. Robot for the AI players, the Neoclassic body for the dealer).
local function describe(outfit: { number }, bundleId: number?): HumanoidDescription
	local desc = Instance.new("HumanoidDescription")
	local ids = table.clone(outfit)
	if bundleId and KNOWN_BUNDLE[bundleId] then
		for _, id in KNOWN_BUNDLE[bundleId] do
			table.insert(ids, id)
		end
	elseif bundleId then
		local ok, bundle = pcall(AssetService.GetBundleDetailsAsync, AssetService, bundleId)
		if ok and type(bundle) == "table" and type(bundle.Items) == "table" then
			for _, item in bundle.Items do
				if item.Type == "Asset" then
					table.insert(ids, item.Id)
				end
			end
		else
			Log.warn("Dealer", `couldn't load bundle {bundleId}; using the default body`)
		end
	end
	-- Every accessory goes in ONE SetAccessories list. (Before, the jacket was set with
	-- includeRigid = true, which replaced the whole list and threw the hair away.)
	local accessories = {}
	for _, id in ids do
		local kind = typeOf(id)
		if kind and FIELD[kind] then
			(desc :: any)[FIELD[kind]] = id
		elseif kind and ACCESSORY[kind] then
			table.insert(accessories, { AccessoryType = ACCESSORY[kind], AssetId = id, IsLayered = false })
		elseif kind and LAYERED[kind] then
			table.insert(accessories, {
				AccessoryType = LAYERED[kind],
				AssetId = id,
				IsLayered = true,
				Order = #accessories + 1,
			})
		end
	end
	if #accessories > 0 then
		local ok, err = pcall(function()
			desc:SetAccessories(accessories, true)
		end)
		if not ok then
			Log.warn("Dealer", `couldn't set accessories: {err}`)
		end
	end
	return desc
end

-- Ground height under a point (the dealer step or the floor), skipping the dealer.
local function groundY(at: Vector3, ignore: { Instance }): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -12, 0), params)
	return if hit then hit.Position.Y else at.Y
end

-- Builds an R15 NPC from a description: no Animate script, no name or health bar, no
-- collisions, root anchored. Used for the dealer and the AI players.
function DealerService.npc(desc: HumanoidDescription, name: string): Model?
	local ok, model =
		pcall(Players.CreateHumanoidModelFromDescription, Players, desc, Enum.HumanoidRigType.R15)
	if not ok or not model then
		Log.warn("Dealer", `couldn't build {name}: {model}`)
		return nil
	end
	local npc = model :: Model
	npc.Name = name
	local animate = npc:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local humanoid = npc:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = humanoid
	end
	for _, d in npc:GetDescendants() do
		if d:IsA("BasePart") then
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	(npc:FindFirstChild("HumanoidRootPart") :: BasePart).Anchored = true
	return npc
end

DealerService.describe = describe

-- Goes up with every rebuild, so a slow build for the last room never lands in this one.
local generation = 0

-- A character wearing one of the looks above.
local function dress(look: Look, name: string): Model?
	local desc = describe(look.outfit, look.body)
	-- A new description's body colours are black (his head showed up black): skin tone.
	local skin = look.skin
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.LeftLegColor = skin
	desc.RightLegColor = skin
	desc.TorsoColor = skin
	desc.HeightScale = look.height
	desc.WidthScale = look.width
	return DealerService.npc(desc, name)
end

-- The Rooftop's DJ, dancing behind the decks at Markers/DjSpot (at the feet).
local function buildDj(spot: BasePart, id: number)
	local dj = dress(DJ, "DJ")
	if not dj then
		return
	end
	if id ~= generation or not spot.Parent then
		dj:Destroy()
		return
	end
	local humanoid = dj:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = dj:FindFirstChild("HumanoidRootPart") :: BasePart
	dj:PivotTo(spot.CFrame * CFrame.new(0, humanoid.HipHeight + root.Size.Y / 2, 0))
	dj.Parent = Workspace
	local animation = Instance.new("Animation")
	animation.AnimationId = DJ_DANCE
	local track = (humanoid:FindFirstChildOfClass("Animator") :: Animator):LoadAnimation(animation)
	track.Looped = true
	track:Play()
end

local function build(map: Model, look: Look, id: number)
	local markers = map:FindFirstChild("Markers")
	local spot = markers and markers:FindFirstChild("DealerSpot")
	if not (spot and spot:IsA("BasePart")) then
		Log.warn("Dealer", "no Markers/DealerSpot in the map; no dealer")
		return
	end
	-- The table centre: the middle of the card areas.
	local sum, n = Vector3.zero, 0
	for _, child in (markers :: Instance):GetChildren() do
		if child:IsA("BasePart") and string.sub(child.Name, 1, 9) == "CardArea_" then
			sum += child.Position
			n += 1
		end
	end
	local centre = if n > 0 then sum / n else Vector3.zero

	local built = dress(look, "Dealer")
	if built then
		local head = built:FindFirstChild("Head")
		local hair = false
		for _, a in built:GetChildren() do
			if a:IsA("Accessory") and a.AccessoryType == Enum.AccessoryType.Hair then
				hair = true
			end
		end
		Log.info(
			"Dealer",
			`look: hair {if hair then "on" else "MISSING"}, head {if head and head:IsA("MeshPart")
				then "dynamic"
				else "plain"}`
		)
	end
	if not built then
		return
	end
	local dealer = built :: Model
	if id ~= generation or not map.Parent then
		dealer:Destroy()
		return
	end
	local humanoid = dealer:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = dealer:FindFirstChild("HumanoidRootPart") :: BasePart
	root.Anchored = true
	-- A little closer than the marker, so his hands reach the deck on the rail.
	local flat = Vector3.new(centre.X - spot.Position.X, 0, centre.Z - spot.Position.Z)
	local pos = spot.Position + (if flat.Magnitude > 0.1 then flat.Unit * 0.6 else Vector3.zero)
	local y = groundY(pos, { dealer, markers :: Instance }) + humanoid.HipHeight + root.Size.Y / 2
	local at = Vector3.new(pos.X, y, pos.Z)
	dealer:PivotTo(CFrame.lookAt(at, Vector3.new(centre.X, y, centre.Z)))
	-- The clients' shared idle schedule.
	dealer:SetAttribute("HR_Dealer", true)
	dealer:SetAttribute("HR_DealerSeed", math.random(1, 2 ^ 30))
	dealer:SetAttribute("HR_DealerEpoch", Workspace:GetServerTimeNow())
	dealer.Parent = Workspace
	Log.info("Dealer", "dealer is at the table")
end

function DealerService.init() end

-- Puts the current room's dealer at the table, in place of any dealer already there.
function DealerService.rebuild()
	generation += 1
	for _, name in { "Dealer", "DJ" } do
		local old = Workspace:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local env = RoomStateService.environment()
	local map = Workspace:FindFirstChild(env.mapName)
	if map and map:IsA("Model") then
		task.spawn(build, map, LOOKS[env.id] or LOOKS.GoldRoom, generation)
		local markers = map:FindFirstChild("Markers")
		local booth = markers and markers:FindFirstChild("DjSpot")
		if booth and booth:IsA("BasePart") then
			task.spawn(buildDj, booth, generation)
		end
	end
end

function DealerService.start()
	DealerService.rebuild()
end

return DealerService
