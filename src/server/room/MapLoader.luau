--!strict
-- STUB until claude/new-rooms lands
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")
local Environments = require(game:GetService("ReplicatedStorage").Shared.Config.Environments)
local MapLoader = {}
function MapLoader.template(env: Environments.Environment): Model?
	local maps = ServerStorage:FindFirstChild("Maps")
	local found = maps and maps:FindFirstChild(env.mapName)
	return if found and found:IsA("Model") then found else nil
end
function MapLoader.applyLook(env: Environments.Environment)
	local yacht = env.id ~= "GoldRoom"
	local l = game:GetService("Lighting")
	l.Ambient = if yacht then Color3.fromRGB(150, 120, 100) else Color3.new(0.306, 0.275, 0.329)
	l.GlobalShadows = true
end
function MapLoader.load(env: Environments.Environment): Model
	for _, c in Workspace:GetChildren() do
		if c:GetAttribute("HR_EnvironmentId") then
			c:Destroy()
		end
	end
	local m = (MapLoader.template(env) :: Model):Clone()
	m.Parent = Workspace
	MapLoader.applyLook(env)
	return m
end
return MapLoader
