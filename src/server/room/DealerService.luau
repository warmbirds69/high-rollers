--!strict
-- The dealer: a real R15 character (Humanoid + Animator) standing at Markers/DealerSpot
-- behind the table, dressed in the outfit ayds picked. The server only builds and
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

-- ayds 2026-12-24: Pinstripe Suit 1.0, Neoclassic Male body, Brown Comma Hair Swoop.
local OUTFIT = { 12847660432, 107282930892007 }
local BODY_BUNDLE = 238419272971162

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
}
local ACCESSORY: { [number]: string } = {
	[8] = "HatAccessory",
	[41] = "HairAccessory",
	[42] = "FaceAccessory",
	[43] = "NeckAccessory",
	[44] = "ShouldersAccessory",
	[45] = "FrontAccessory",
	[46] = "BackAccessory",
	[47] = "WaistAccessory",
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
local KNOWN_TYPE: { [number]: number } = {
	[107282930892007] = 41, -- Brown Comma Hair Swoop: hair accessory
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
	if bundleId then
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
	local layered = {}
	local extra: { [string]: { string } } = {}
	for _, id in ids do
		local kind = typeOf(id)
		if kind and FIELD[kind] then
			(desc :: any)[FIELD[kind]] = id
		elseif kind and ACCESSORY[kind] then
			local field = ACCESSORY[kind]
			extra[field] = extra[field] or {}
			table.insert(extra[field], tostring(id))
		elseif kind and LAYERED[kind] then
			table.insert(layered, {
				AccessoryType = LAYERED[kind],
				AssetId = id,
				IsLayered = true,
				Order = #layered + 1,
			})
		end
	end
	for field, list in extra do
		(desc :: any)[field] = table.concat(list, ",")
	end
	if #layered > 0 then
		pcall(function()
			desc:SetAccessories(layered, true)
		end)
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

local function build(map: Model)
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

	local desc = describe(OUTFIT, BODY_BUNDLE)
	-- A new description's body colours are black (his head showed up black): skin tone.
	local skin = Color3.fromRGB(214, 164, 126)
	desc.HeadColor = skin
	desc.LeftArmColor = skin
	desc.RightArmColor = skin
	desc.LeftLegColor = skin
	desc.RightLegColor = skin
	desc.TorsoColor = skin
	-- A touch taller than a player, so he stands out behind the table.
	desc.HeightScale = math.max(desc.HeightScale, 1.08)
	desc.WidthScale = math.max(desc.WidthScale, 1.04)
	local built = DealerService.npc(desc, "Dealer")
	if built and not built:FindFirstChildWhichIsA("Accessory") then
		Log.warn("Dealer", `dealer has no hair (HairAccessory = "{desc.HairAccessory}")`)
	end
	if not built then
		return
	end
	local dealer = built :: Model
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

function DealerService.start()
	local env = RoomStateService.environment()
	local map = Workspace:FindFirstChild(env.mapName)
	if map and map:IsA("Model") then
		task.spawn(build, map)
	end
end

return DealerService
