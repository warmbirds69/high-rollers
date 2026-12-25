--!strict
-- Puts a room's map in Workspace and its lighting, sky and water around it.
-- Every map waits in ServerStorage.Maps (room.project.json); only the room in use is in
-- Workspace, so players never download the others.

local Lighting = game:GetService("Lighting")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Environments = require(game:GetService("ReplicatedStorage").Shared.Config.Environments)
local RoomLooks = require(script.Parent.RoomLooks)

local MapLoader = {}

-- Marks what applyLook added, so the next room can take it away.
local LOOK_TAG = "HR_RoomLook"

-- The untouched copy of a room's map, or nil if this place doesn't have it.
function MapLoader.template(env: Environments.Environment): Model?
	local maps = ServerStorage:FindFirstChild("Maps")
	local map = maps and maps:FindFirstChild(env.mapName)
	return if map and map:IsA("Model") then map else nil
end

local function apply(item: Instance, properties: { [string]: any })
	for name, value in properties do
		(item :: any)[name] = value
	end
end

-- The named effect in Lighting, made if the place file doesn't have it.
local function effect(class: string, name: string): Instance
	local found = Lighting:FindFirstChildOfClass(class :: any)
	if found then
		return found
	end
	local made = Instance.new(class :: any) :: Instance
	made.Name = name
	made.Parent = Lighting
	return made
end

-- Lighting, sky and water for a room. Safe to call again: it takes away what the last room added.
function MapLoader.applyLook(env: Environments.Environment)
	local look: RoomLooks.Look = RoomLooks.byId[env.id] or RoomLooks.byId.GoldRoom
	local base = RoomLooks.base
	for _, place in { Lighting :: Instance, Workspace.Terrain } do
		for _, child in place:GetChildren() do
			if child:GetAttribute(LOOK_TAG) then
				child:Destroy()
			end
		end
	end

	apply(Lighting, base.lighting)
	apply(Lighting, look.lighting or {})
	local function tune(class: string, name: string, usual: { [string]: any }, own: { [string]: any }?)
		local item = effect(class, name)
		apply(item, usual)
		apply(item, own or {})
	end
	tune("Atmosphere", "Atmosphere", base.atmosphere, look.atmosphere)
	tune("BloomEffect", "Bloom", base.bloom, look.bloom)
	tune("SunRaysEffect", "SunRays", base.sunRays, look.sunRays)
	tune("ColorCorrectionEffect", "Grade", base.grade, look.grade)

	local function add(class: string, properties: { [string]: any }?, parent: Instance)
		if properties then
			local item = Instance.new(class :: any) :: Instance
			apply(item, properties)
			item:SetAttribute(LOOK_TAG, true)
			item.Parent = parent
		end
	end
	add("Sky", look.sky, Lighting)
	add("Clouds", look.clouds, Workspace.Terrain)

	local terrain = Workspace.Terrain
	terrain:Clear()
	local water = look.water
	if water then
		apply(terrain, water.properties)
		for _, block in water.boxes do
			terrain:FillBlock(block.cframe, block.size, Enum.Material.Water)
		end
	end
end

-- Makes this room's map the one in Workspace and returns it.
function MapLoader.load(env: Environments.Environment): Model
	local template = MapLoader.template(env)
	for _, child in Workspace:GetChildren() do
		-- Without a copy in ServerStorage, a map already in Workspace is the one to use.
		if child:GetAttribute("HR_EnvironmentId") ~= nil and (template or child.Name ~= env.mapName) then
			child:Destroy()
		end
	end
	if template then
		template:Clone().Parent = Workspace
	end
	MapLoader.applyLook(env)
	local map = Workspace:FindFirstChild(env.mapName)
	assert(map and map:IsA("Model"), `[HR:Room] map "{env.mapName}" is not in ServerStorage.Maps`)
	return map
end

return MapLoader
