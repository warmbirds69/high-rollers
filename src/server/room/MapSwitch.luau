--!strict
-- Changes the room's map while people are in it (Manage server > Map).
--
-- The live map's Model, Seats and Markers stay the same instances: they move to where the
-- new map has them, and everything else (chairs, table, walls, decor) is replaced. So nobody
-- is unseated (a character is welded to its Seat and moves with it), and server and client
-- code that holds on to a seat or a marker keeps working.
--
-- Room attributes (ReplicatedStorage.HR_Room) while it happens:
--   MovingTo       the map being put in place; clients cover the view meanwhile ("" = none)
--   NextMap        the map waiting for the table game to end ("" = none)
--   EnvironmentId  set once the new map stands

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local MapChange = require(ReplicatedStorage.Shared.Room.MapChange)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local DealerService = require(script.Parent.DealerService)
local MapLoader = require(script.Parent.MapLoader)
local RoomMap = require(script.Parent.RoomMap)
local RoomStateService = require(script.Parent.RoomStateService)
local TableGame = require(script.Parent.TableGame)

local MapSwitch = {}

type Result = { ok: boolean, message: string? }

local COVER_TIME = 0.8 -- the clients' covers have faded in by then
local SETTLE_TIME = 1.6 -- for the new map to reach everyone and load
local AFTER_GAME = 5 -- the winner gets their moment first

-- Folders whose parts are moved, not replaced.
local KEPT = { "TableSeats", "AudienceSpots", "Markers" }

local moving = false
local waiting: string? = nil

local function folder(): Instance
	return ReplicatedStorage:WaitForChild("HR_Room")
end

local function setWaiting(id: string?)
	waiting = id
	folder():SetAttribute("NextMap", id or "")
end

-- Moves the parts of one kept folder to where `to` has them, with `to`'s own children
-- (a seat's chair). Parts only one of the maps has come and go.
local function movePlaces(from: Instance, to: Instance)
	for _, place in from:GetChildren() do
		if not to:FindFirstChild(place.Name) then
			place:Destroy()
		end
	end
	for _, target in to:GetChildren() do
		local place = from:FindFirstChild(target.Name)
		if place and place:IsA("BasePart") and target:IsA("BasePart") then
			for _, child in place:GetChildren() do
				if not child:IsA("JointInstance") then -- the SeatWeld holds whoever sits there
					child:Destroy()
				end
			end
			place.Size = target.Size
			place.CFrame = target.CFrame
			for _, child in target:GetChildren() do
				child.Parent = place
			end
		else
			target.Parent = from
		end
	end
end

local function put(live: Model, fresh: Model)
	for _, name in KEPT do
		movePlaces(live:FindFirstChild(name) :: Instance, fresh:FindFirstChild(name) :: Instance)
	end
	for _, child in live:GetChildren() do
		if not table.find(KEPT, child.Name) then
			child:Destroy()
		end
	end
	for _, child in fresh:GetChildren() do
		if not table.find(KEPT, child.Name) then
			child.Parent = live
		end
	end
	for name in live:GetAttributes() do
		live:SetAttribute(name, fresh:GetAttribute(name))
	end
	for name, value in fresh:GetAttributes() do
		live:SetAttribute(name, value)
	end
	live.Name = fresh.Name
	fresh:Destroy()
end

local function run(env: Environments.Environment, live: Model, template: Model)
	moving = true
	setWaiting(nil)
	folder():SetAttribute("MovingTo", env.id)
	task.wait(COVER_TIME)
	local ok, err = pcall(function()
		put(live, template:Clone())
		MapLoader.applyLook(env)
	end)
	if ok then
		RoomStateService.setEnvironment(env)
		DealerService.rebuild()
		Log.info("Map", `the room is now {env.displayName}`)
		task.wait(SETTLE_TIME)
	else
		Log.warn("Map", `changing to {env.id} failed: {tostring(err)}`)
	end
	folder():SetAttribute("MovingTo", "")
	moving = false
end

-- Starts the change, or says why this map can't be used.
local function begin(id: string): Result
	local env = Environments.byId[id]
	local live = Workspace:FindFirstChild(RoomStateService.environment().mapName)
	local template = env and MapLoader.template(env)
	local problems = if template then RoomMap.problems(template, env) else { "the map is missing" }
	if #problems > 0 or not (template and live and live:IsA("Model")) then
		Log.warn("Map", `can't change to {id}: {table.concat(problems, "; ")}`)
		return { ok = false, message = "That map isn't available right now." }
	end
	task.spawn(run, env, live, template)
	return { ok = true }
end

local function request(player: Player, id: string): Result
	if not RoomStateService.isStaff(player) then
		return { ok = false, message = "Only the host and mods can change the map." }
	end
	local name = Environments.byId[id].displayName
	local outcome = MapChange.decide({
		current = RoomStateService.environment().id,
		next = waiting,
		playing = TableGame.current() ~= nil,
		moving = moving,
	}, id)
	if outcome == "Busy" then
		return { ok = false, message = "The map is already changing." }
	elseif outcome == "Already" then
		return { ok = false, message = "The room is already here." }
	elseif outcome == "Waiting" then
		return { ok = true }
	elseif outcome == "CallOff" then
		setWaiting(nil)
		NetServer.fireAll("Moderation_Announce", `{player.DisplayName} kept the room at {name}`, false)
		return { ok = true }
	elseif outcome == "AfterGame" then
		setWaiting(id)
		NetServer.fireAll(
			"Moderation_Announce",
			`{player.DisplayName} is moving the room to {name} after this game`,
			false
		)
		return { ok = true }
	end
	local result = begin(id)
	if result.ok then
		NetServer.fireAll("Moderation_Announce", `{player.DisplayName} moved the room to {name}`, false)
	end
	return result
end

-- True while the map is being swapped: no table game may start.
function MapSwitch.isMoving(): boolean
	return moving
end

-- True while a map waits for the table game to end.
function MapSwitch.isWaiting(): boolean
	return waiting ~= nil
end

function MapSwitch.init()
	folder():SetAttribute("MovingTo", "")
	folder():SetAttribute("NextMap", "")
	NetServer.handle("Room_SetMap", request)
end

function MapSwitch.start()
	folder():GetAttributeChangedSignal("Game"):Connect(function()
		if TableGame.current() or not waiting then
			return
		end
		task.wait(AFTER_GAME)
		-- Another game may have started by now, or the change been called off or made already.
		local id = waiting
		if id and not moving and not TableGame.current() and not begin(id).ok then
			setWaiting(nil)
		end
	end)
end

return MapSwitch
