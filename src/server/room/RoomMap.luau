--!strict
-- Finds the room's map in Workspace and checks it has everything the server needs.
-- A broken map stops the room with a clear error instead of seating players wrongly.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Environments = require(ReplicatedStorage.Shared.Config.Environments)

local RoomMap = {}

export type Map = {
	model: Model,
	tableSeats: { Seat }, -- by index
	audienceSpots: { Seat }, -- by index
	camera: BasePart,
}

local function collect(folder: Instance?, prefix: string, count: number, problems: { string }): { Seat }
	local list: { Seat } = {}
	if not folder then
		table.insert(problems, `missing folder for {prefix}`)
		return list
	end
	for i = 1, count do
		local seat = folder:FindFirstChild(`{prefix}_{i}`)
		if seat and seat:IsA("Seat") then
			list[i] = seat
		else
			table.insert(problems, `missing Seat {prefix}_{i}`)
		end
	end
	return list
end

-- Everything the server needs from a map, and what is wrong with it.
local function read(model: Instance, env: Environments.Environment): (Map, { string })
	local problems: { string } = {}
	local tableSeats = collect(model:FindFirstChild("TableSeats"), "Seat", env.tableSeats, problems)
	local audienceSpots = collect(model:FindFirstChild("AudienceSpots"), "Spot", env.audienceSpots, problems)
	local markers = model:FindFirstChild("Markers")
	local camera = markers and markers:FindFirstChild("RoomCamera")
	if not (camera and camera:IsA("BasePart")) then
		table.insert(problems, "missing Markers/RoomCamera")
	end
	local host = tableSeats[env.hostSeat]
	if host and host:GetAttribute("HR_Host") ~= true then
		table.insert(problems, `Seat_{env.hostSeat} is not marked HR_Host`)
	end
	return {
		model = model :: Model,
		tableSeats = tableSeats,
		audienceSpots = audienceSpots,
		camera = camera :: BasePart,
	},
		problems
end

-- What a map lacks (empty = it can be used).
function RoomMap.problems(model: Instance, env: Environments.Environment): { string }
	local _, problems = read(model, env)
	return problems
end

function RoomMap.load(env: Environments.Environment): Map
	local model = workspace:FindFirstChild(env.mapName)
	assert(
		model and model:IsA("Model"),
		`[HR:Room] map "{env.mapName}" is not in Workspace (check room.project.json)`
	)

	-- Roblox's starter place comes with a white spawn pad and a baseplate at the origin, right under
	-- the table. The map brings its own floor and spawn, so they go.
	for _, name in { "SpawnLocation", "Baseplate" } do
		local leftover = workspace:FindFirstChild(name)
		if leftover and leftover:IsA("BasePart") then
			leftover:Destroy()
		end
	end

	local map, problems = read(model, env)
	assert(#problems == 0, `[HR:Room] map "{env.mapName}" is incomplete: {table.concat(problems, "; ")}`)
	return map
end

return RoomMap
