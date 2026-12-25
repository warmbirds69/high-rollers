--!strict
-- Settings > "Potato mode": a plainer world for slow phones and PCs. It only changes what
-- this player sees, and turning it off puts every changed property back.
--
-- What it does: no shadows, bloom or shiny reflections, flat materials, the room's small
-- fill lights and ambient particles off, and small decorations hidden (map parts opt in
-- with an HR_Detail attribute, tools/maps). Avatars, cards and the effects players
-- bought keep their look. Everything is reversible because each change is remembered.

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local GraphicsController = {}

local ATTRIBUTE = "HR_PotatoMode"

-- Stands in for the fill lights and shadows that are switched off.
local AMBIENT_BOOST = 2.3

type Change = { was: any, now: any }

local changes: { [Instance]: { [string]: Change } } = {}
local connections: { RBXScriptConnection } = {}
local active = false

local function change(item: Instance, property: string, value: any)
	local object = item :: any
	local was = object[property]
	local record = changes[item]
	if was == value or (record and record[property] and record[property].now == was) then
		return -- already changed
	end
	object[property] = value
	local known: { [string]: Change } = record or {}
	changes[item] = known
	-- Read it back: colours and numbers are stored rounded.
	known[property] = { was = was, now = object[property] }
end

local function restore(item: Instance)
	local record = changes[item]
	if not record then
		return
	end
	changes[item] = nil
	for property, entry in record do
		local object = item :: any
		-- If something else has set it since, that newer value wins.
		if object[property] == entry.now then
			object[property] = entry.was
		end
	end
end

local function inAvatar(part: BasePart): boolean
	local model = part:FindFirstAncestorOfClass("Model")
	return model ~= nil and model:FindFirstChildOfClass("Humanoid") ~= nil
end

local function inMap(item: Instance): boolean
	local at = item.Parent
	while at and at ~= Workspace do
		if at:GetAttribute("HR_EnvironmentId") ~= nil then
			return true
		end
		at = at.Parent
	end
	return false
end

local function simplify(item: Instance)
	if item:IsA("BasePart") then
		if inAvatar(item) then
			return
		end
		if item:GetAttribute("HR_Detail") == true then
			change(item, "LocalTransparencyModifier", 1)
		elseif item.Material ~= Enum.Material.Neon then
			change(item, "Material", Enum.Material.SmoothPlastic)
			change(item, "Reflectance", 0)
		end
	elseif item:IsA("Light") then
		change(item, "Shadows", false)
		if item:IsA("PointLight") and inMap(item) then
			change(item, "Enabled", false)
		end
	elseif item:IsA("ParticleEmitter") and inMap(item) then
		change(item, "Enabled", false)
	end
end

local function brighter(color: Color3): Color3
	return Color3.new(
		math.min(color.R * AMBIENT_BOOST, 1),
		math.min(color.G * AMBIENT_BOOST, 1),
		math.min(color.B * AMBIENT_BOOST, 1)
	)
end

local function simplifyEffect(effect: Instance)
	-- Not BlurEffect: that one is the loading screen's fade.
	if effect:IsA("BloomEffect") or effect:IsA("DepthOfFieldEffect") or effect:IsA("SunRaysEffect") then
		change(effect, "Enabled", false)
	end
end

local function simplifyLighting()
	change(Lighting, "GlobalShadows", false)
	change(Lighting, "EnvironmentSpecularScale", 0)
	change(Lighting, "Ambient", brighter(Lighting.Ambient))
	for _, effect in Lighting:GetChildren() do
		simplifyEffect(effect)
	end
end

local function turnOn()
	simplifyLighting()
	for _, item in Workspace:GetDescendants() do
		simplify(item)
	end
	table.insert(connections, Workspace.DescendantAdded:Connect(simplify))
	table.insert(connections, Workspace.DescendantRemoving:Connect(restore))
	-- Another map brings its own light (server MapSwitch).
	table.insert(
		connections,
		Lighting.Changed:Connect(function(property)
			if
				property == "GlobalShadows"
				or property == "EnvironmentSpecularScale"
				or property == "Ambient"
			then
				simplifyLighting()
			end
		end)
	)
	table.insert(connections, Lighting.ChildAdded:Connect(simplifyEffect))
	table.insert(connections, Lighting.ChildRemoved:Connect(restore))
end

local function turnOff()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	local items = {}
	for item in changes do
		table.insert(items, item)
	end
	for _, item in items do
		restore(item)
	end
end

-- True while this player has potato mode on.
function GraphicsController.isPotato(): boolean
	return Players.LocalPlayer:GetAttribute(ATTRIBUTE) == true
end

function GraphicsController.start()
	local function update()
		local wanted = GraphicsController.isPotato()
		if wanted == active then
			return
		end
		active = wanted
		if wanted then
			turnOn()
		else
			turnOff()
		end
	end
	Players.LocalPlayer:GetAttributeChangedSignal(ATTRIBUTE):Connect(update)
	update()
end

return GraphicsController
