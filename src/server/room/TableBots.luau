--!strict
-- The AI players at the table are real R15 characters (ayds 2026-12-24: the Mr. Robot
-- bundle), sitting in the seat they play from. No floating robot icons any more.
--
-- TableBots.sync({ { seat, name } }) puts a character in every listed seat and removes
-- the rest; table games call it whenever their players change. The look is built once
-- and cloned. They never collide and aren't Players, so seating code ignores them.
-- Clients pose them seated (Controllers/DealerController).

local Workspace = game:GetService("Workspace")

local Log = require(game:GetService("ReplicatedStorage").Shared.Util.Log)
local RoomStateService = require(script.Parent.RoomStateService)
local DealerService = require(script.Parent.DealerService)

local TableBots = {}

local MR_ROBOT = 279 -- bundle

local template: Model? = nil
local building = false
local wanted: { { seat: number, name: string } } = {}
local placed: { [number]: Model } = {} -- seat -> character
local folder: Folder? = nil

local function seatPart(index: number): BasePart?
	local env = RoomStateService.environment()
	local map = Workspace:FindFirstChild(env.mapName)
	local seats = map and map:FindFirstChild("TableSeats")
	local seat = seats and seats:FindFirstChild(`Seat_{index}`)
	return if seat and seat:IsA("BasePart") then seat else nil
end

local function tableCentre(): Vector3
	local env = RoomStateService.environment()
	local map = Workspace:FindFirstChild(env.mapName)
	local markers = map and map:FindFirstChild("Markers")
	local sum, n = Vector3.zero, 0
	if markers then
		for _, child in markers:GetChildren() do
			if child:IsA("BasePart") and string.sub(child.Name, 1, 9) == "CardArea_" then
				sum += child.Position
				n += 1
			end
		end
	end
	return if n > 0 then sum / n else Vector3.zero
end

local function place(seatIndex: number, name: string): Model?
	local seat = seatPart(seatIndex)
	if not (template and seat) then
		return nil
	end
	local bot = template:Clone()
	bot.Name = `Bot_{seatIndex}`
	bot:SetAttribute("HR_Bot", true)
	bot:SetAttribute("HR_BotName", name)
	bot:SetAttribute("HR_Seat", seatIndex)
	local root = bot:FindFirstChild("HumanoidRootPart") :: BasePart
	-- Hips just above the cushion, a little back in the chair, facing the table.
	local top = seat.Position + seat.CFrame.UpVector * (seat.Size.Y / 2)
	local centre = tableCentre()
	local flat = Vector3.new(centre.X - top.X, 0, centre.Z - top.Z)
	local back = if flat.Magnitude > 0.1 then -flat.Unit * 0.25 else Vector3.zero
	local at = top + back + Vector3.new(0, 0.4 + root.Size.Y / 2, 0)
	bot:PivotTo(CFrame.lookAt(at, Vector3.new(centre.X, at.Y, centre.Z)))
	bot.Parent = folder
	return bot
end

local function apply()
	local keep: { [number]: boolean } = {}
	for _, w in wanted do
		keep[w.seat] = true
		local have = placed[w.seat]
		if have and have:GetAttribute("HR_BotName") ~= w.name then
			have:SetAttribute("HR_BotName", w.name)
		end
		if not have or not have.Parent then
			local bot = place(w.seat, w.name)
			if bot then
				placed[w.seat] = bot
			end
		end
	end
	for seat, bot in placed do
		if not keep[seat] then
			bot:Destroy()
			placed[seat] = nil
		end
	end
end

local function buildTemplate()
	if template or building then
		return
	end
	building = true
	task.spawn(function()
		local desc = DealerService.describe({}, MR_ROBOT)
		-- A new description's body colours are black; give the robot a steel finish.
		local steel = Color3.fromRGB(163, 168, 178)
		desc.HeadColor = steel
		desc.LeftArmColor = steel
		desc.RightArmColor = steel
		desc.LeftLegColor = steel
		desc.RightLegColor = steel
		desc.TorsoColor = steel
		template = DealerService.npc(desc, "Bot")
		building = false
		if template then
			Log.info("TableBots", "AI player look ready")
			apply()
		end
	end)
end

function TableBots.sync(list: { { seat: number, name: string } })
	wanted = list
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "HR_TableBots"
		f.Parent = Workspace
		folder = f
	end
	if not template then
		buildTemplate()
		return
	end
	apply()
end

return TableBots
