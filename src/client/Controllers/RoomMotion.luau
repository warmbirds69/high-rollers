--!strict
-- What moves in the rooms with a view: boats bob, gulls and helicopters circle, clouds and
-- lightning go past the jet, the party's screen keeps the beat. Map parts opt in with the
-- HR_Motion tag and an HR_Motion attribute naming the kind (tools/maps/kit.luau), so
-- changing the map needs nothing here. "Reduce motion" and "Potato mode" hold it all still.
--
-- Lightning and turbulence come from the server's clock, so the whole room sees and feels
-- them together without a message being sent.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)

local RoomMotion = {}

local TAG = "HR_Motion"

-- One strike in every BOLT_EVERY seconds and one rough patch in every ROUGH_EVERY, each at
-- a moment picked from its number.
local BOLT_EVERY, BOLT_LASTS = 13, 0.55
local ROUGH_EVERY, ROUGH_LASTS = 64, 7
local ROUGH_SHAKE = 0.09 -- studs the camera is thrown about
local BOLT_LIGHT = 9 -- brightness of the flash in the cabin

type Moment = {
	t: number, -- the server's time
	still: boolean,
	flash: number, -- 0-1, how bright the lightning is right now
	flashSide: number, -- -1 or 1, the side of the plane it strikes on
	rough: boolean,
}
type Update = (frame: Moment) -> ()

local movers: { [Instance]: Update } = {}

local function number(item: Instance, name: string, default: number): number
	local value = item:GetAttribute(name)
	return if type(value) == "number" then value else default
end

local kinds: { [string]: (item: Instance) -> Update? } = {}

-- Rocks and rises on the water. Roll in degrees, Lift in studs, Every in seconds.
function kinds.Bob(item)
	local thing = item :: PVInstance
	local home = thing:GetPivot()
	local roll, lift = math.rad(number(item, "Roll", 2)), number(item, "Lift", 0.1)
	local speed = math.pi * 2 / number(item, "Every", 6)
	return function(frame)
		local p = if frame.still then 0 else frame.t * speed
		thing:PivotTo(
			home
				* CFrame.new(0, math.sin(p) * lift, 0)
				* CFrame.Angles(math.sin(p * 0.7) * roll * 0.5, 0, math.sin(p + 0.8) * roll)
		)
	end
end

-- Flies round the place it was built at, facing the way it goes. Speed in radians a second,
-- Bank in degrees. A part called HeliRotor spins.
function kinds.Circle(item)
	local thing = item :: PVInstance
	local home = thing:GetPivot().Position
	local radius, speed = number(item, "Radius", 20), number(item, "Speed", 0.1)
	local phase, bank = number(item, "Phase", 0), math.rad(number(item, "Bank", 14))
	local rotor = item:FindFirstChild("HeliRotor") :: BasePart?
	local rotorAt = if rotor then thing:GetPivot():ToObjectSpace(rotor.CFrame) else CFrame.identity
	return function(frame)
		local a = phase + (if frame.still then 0 else frame.t * speed)
		local at = home
			+ Vector3.new(math.cos(a) * radius, math.sin(a * 2.3) * radius * 0.04, math.sin(a) * radius)
		local ahead = Vector3.new(-math.sin(a), 0, math.cos(a))
		local pose = CFrame.lookAt(at, at + ahead) * CFrame.Angles(0, 0, -bank)
		thing:PivotTo(pose)
		if rotor then
			rotor.CFrame = pose
				* rotorAt
				* CFrame.Angles(0, if frame.still then 0 else (frame.t * 27) % (math.pi * 2), 0)
		end
	end
end

-- Goes past along Z and starts again at the front.
function kinds.Drift(item)
	local part = item :: BasePart
	local home = part.CFrame
	local from, to = number(item, "From", -100), number(item, "To", 100)
	local speed = number(item, "Speed", 20)
	return function(frame)
		if not frame.still then
			local z = from + (home.Z - from + frame.t * speed) % (to - from)
			part.CFrame = home + Vector3.new(0, 0, z - home.Z)
		end
	end
end

-- Slides to and fro: the light in the pool. Reach in studs.
function kinds.Sway(item)
	local part = item :: BasePart
	local home = part.CFrame
	local reach, speed = number(item, "Reach", 0.3), math.pi * 2 / number(item, "Every", 7)
	return function(frame)
		local p = if frame.still then 0 else frame.t * speed
		part.CFrame = home * CFrame.new(math.sin(p) * reach, 0, math.cos(p * 0.8) * reach)
	end
end

-- A lightning bolt outside, on one side of the plane.
function kinds.Bolt(item)
	local part = item :: BasePart
	local side = number(item, "Side", 1)
	return function(frame)
		part.Transparency = if frame.flashSide == side and frame.flash > 0.25 then 0 else 1
	end
end

-- The light it throws into the cabin.
function kinds.BoltLight(item)
	local side = number(item, "Side", 1)
	local light = item:FindFirstChildWhichIsA("Light")
	return if light
		then function(frame)
			light.Brightness = if frame.flashSide == side then frame.flash * BOLT_LIGHT else 0
		end
		else nil
end

-- The cabin screen: "Calm" or "Rough".
function kinds.SeatBelt(item)
	local calm, rough = item:FindFirstChild("Calm", true), item:FindFirstChild("Rough", true)
	if not (calm and rough and calm:IsA("GuiObject") and rough:IsA("GuiObject")) then
		return nil
	end
	return function(frame)
		calm.Visible = not frame.rough
		rough.Visible = frame.rough
	end
end

-- Bars that jump to a beat.
function kinds.Equaliser(item)
	local bars: { Frame } = {}
	for _, child in item:GetDescendants() do
		if child:IsA("Frame") and child.Name == "Bar" then
			table.insert(bars, child)
		end
	end
	local drawn = 0
	return function(frame)
		-- 20 times a second is plenty, and it's the only thing here that redraws a screen.
		if frame.still or frame.t - drawn < 0.05 then
			return
		end
		drawn = frame.t
		local beat = 1 - (frame.t * 2.05) % 1 -- 123 beats a minute
		for _, bar in bars do
			local i = bar.LayoutOrder
			local wave = 0.5 + 0.5 * math.noise(i * 0.35, frame.t * 2.4)
			local low = math.max(0, 1 - i / 14) * beat * 0.35
			bar.Size = UDim2.new(0, bar.Size.X.Offset, math.clamp(0.08 + wave * 0.55 + low, 0.06, 0.95), 0)
		end
	end
end

local function add(item: Instance)
	local kind = item:GetAttribute(TAG)
	local make = if type(kind) == "string" then kinds[kind] else nil
	-- Not the copies waiting in storage, and not the menu's picture of a room.
	if not make or not item:IsDescendantOf(Workspace) then
		return
	end
	local update = make(item)
	if update then
		movers[item] = update
	end
end

-- How far into the event in slot `every` we are: seconds since it began (negative before),
-- and its number. Everyone gets the same answer.
local function since(t: number, every: number, lasts: number, salt: number): (number, number)
	local slot = math.floor(t / every)
	local starts = Random.new(slot * 7 + salt):NextNumber(0, every - lasts)
	return t - slot * every - starts, slot
end

function RoomMotion.start()
	for _, item in CollectionService:GetTagged(TAG) do
		add(item)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(item)
		task.wait(0.5) -- its parts may arrive after it
		add(item)
	end)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(item)
		movers[item] = nil
	end)

	local me = Players.LocalPlayer
	local heard, felt = -1, -1
	local wasStill = false
	RunService.Heartbeat:Connect(function()
		if next(movers) == nil then
			return
		end
		local still = me:GetAttribute("HR_ReducedMotion") == true or me:GetAttribute("HR_PotatoMode") == true
		if still and wasStill then
			return
		end
		wasStill = still

		local t = Workspace:GetServerTimeNow()
		local frame: Moment = { t = t, still = still, flash = 0, flashSide = 0, rough = false }
		if not still and workspace:FindFirstChild("SkyJet") then
			local ago, strike = since(t, BOLT_EVERY, BOLT_LASTS, 11)
			if ago >= 0 and ago < BOLT_LASTS then
				-- Two quick flashes, the second one fading.
				frame.flash = if ago < 0.09 then 1 elseif ago < 0.17 then 0.1 else 1 - (ago - 0.17) / 0.38
				frame.flashSide = if strike % 3 == 0 then -1 else 1
			end
			-- The thunder follows the light.
			if ago > 1.1 and ago < 2 and heard ~= strike then
				heard = strike
				if me:GetAttribute("HR_RoomSound") ~= false then
					Sfx.play("thunder")
				end
			end
			local into, patch = since(t, ROUGH_EVERY, ROUGH_LASTS, 29)
			frame.rough = into >= -1.5 and into < ROUGH_LASTS -- the sign lights up just before
			if into >= 0 and into < ROUGH_LASTS and felt ~= patch then
				felt = patch
				RoomCamera.kick(ROUGH_SHAKE, ROUGH_LASTS - into)
				RoomCamera.wave(ROUGH_LASTS - into)
			end
		end
		for _, update in movers do
			update(frame)
		end
	end)
end

return RoomMotion
