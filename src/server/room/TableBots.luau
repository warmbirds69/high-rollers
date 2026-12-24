--!strict
-- The AI players at the table are real R15 characters (ayds 2026-12-24: the Mr. Robot
-- bundle), sitting in the seat they play from. No floating robot icons any more.
--
-- A listed seat with a person in it gets no character: they left the game but kept their
-- chair, and the AI player only plays their spot. It sits down once they get up.
--
-- TableBots.sync({ { seat, name } }) puts a character in every listed seat and removes
-- the rest; table games call it whenever their players change. The look is built once
-- and cloned. They never collide and aren't Players, so seating code ignores them.
-- They sit in an invisible seat of their own and play the standard sit animation.

local Workspace = game:GetService("Workspace")

local Log = require(game:GetService("ReplicatedStorage").Shared.Util.Log)
local RoomStateService = require(script.Parent.RoomStateService)
local DealerService = require(script.Parent.DealerService)
local SeatService = require(script.Parent.SeatService)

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

-- The R15 sit animation from Roblox's default Animate script: the same pose a player
-- gets in a seat. Played on the server, so every client sees it.
local SIT_ANIMATION = "rbxassetid://2506281703"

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
	local humanoid = bot:FindFirstChildOfClass("Humanoid") :: Humanoid
	-- They sit for real, like players: an invisible seat of their own on top of the
	-- map's chair (the map seats are watched by SeatService and only take players).
	local own = Instance.new("Seat")
	own.Name = "BotSeat"
	own.Size = seat.Size
	own.CFrame = seat.CFrame
	own.Transparency = 1
	own.Anchored = true
	own.CanCollide = false
	own.CanQuery = false
	own.CanTouch = false
	-- Move the character first: a pivot moves everything in the model, seat included.
	bot:PivotTo(seat.CFrame * CFrame.new(0, 2.5, 0))
	own.Parent = bot
	own.CFrame = seat.CFrame
	root.Anchored = false
	bot.Parent = folder
	own:Sit(humanoid)
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		local animation = Instance.new("Animation")
		animation.AnimationId = SIT_ANIMATION
		local ok, track = pcall(function()
			return animator:LoadAnimation(animation)
		end)
		if ok and track then
			track.Looped = true
			track.Priority = Enum.AnimationPriority.Core
			track:Play(0)
		else
			Log.warn("TableBots", `sit animation failed: {tostring(track)}`)
		end
	end
	task.delay(1, function()
		if bot.Parent and humanoid.SeatPart ~= own then
			Log.warn("TableBots", `AI player in seat {seatIndex} didn't sit; holding it in place`)
			root.Anchored = true
			own.Parent = nil
			bot:PivotTo(seat.CFrame * CFrame.new(0, 1.6, 0))
		end
	end)
	return bot
end

local function apply()
	local keep: { [number]: boolean } = {}
	for _, w in wanted do
		if SeatService.tableOccupant(w.seat) ~= 0 then
			continue
		end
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

-- hold = true (Called Bluff): their seats are held right away, even before the look is
-- built, so nobody joining, changing seat or being moved by the host lands in an AI
-- player's chair; people take one over only by joining the game. Without hold (Stop the Ball),
-- sitting down in an AI player's seat takes it over, and the game removes that AI player.
function TableBots.sync(list: { { seat: number, name: string } }, hold: boolean?)
	wanted = list
	local seats = {}
	if hold then
		for _, w in list do
			table.insert(seats, w.seat)
		end
	end
	SeatService.holdSeats(seats)
	if not folder then
		local f = Instance.new("Folder")
		f.Name = "HR_TableBots"
		f.Parent = Workspace
		folder = f
		for index = 1, SeatService.tableSeatCount() do
			local seat = seatPart(index)
			if seat then
				seat:GetAttributeChangedSignal("HR_OccupantUserId"):Connect(function()
					task.defer(apply)
				end)
			end
		end
	end
	if not template then
		buildTemplate()
		return
	end
	apply()
end

return TableBots
