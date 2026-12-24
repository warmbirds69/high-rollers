--!strict
-- Building blocks shared by the effects around a seat: SeatAuras and Entrances.
-- Seat frame: -Z faces the table, +Z is behind the chair, the cushion top is at +0.3.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local RoomContext = require(script.Parent.RoomContext)

local SeatFx = {}

SeatFx.SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
SeatFx.SMOKE = "rbxasset://textures/particles/smoke_main.dds"
SeatFx.FIRE = "rbxasset://textures/particles/fire_main.dds"

-- The seat a player is in, at the table or in the audience.
function SeatFx.seatOf(player: Player): BasePart?
	local context = RoomContext.get()
	local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	if not (spot and context) then
		return nil
	end
	local list = if spot.kind == "table" then context.tableSeats else context.audienceSpots
	return list[spot.index]
end

-- A part that is only there to be looked at.
function SeatFx.part(
	parent: Instance,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	if shape then
		p.Shape = shape
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

-- An unseen part that holds attachments, particles and lights.
function SeatFx.holder(parent: Instance, cf: CFrame, size: Vector3?): Part
	local p =
		SeatFx.part(parent, size or Vector3.one * 0.2, cf, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	p.Transparency = 1
	return p
end

function SeatFx.attachment(parent: BasePart, cf: CFrame): Attachment
	local a = Instance.new("Attachment")
	a.CFrame = cf
	a.Parent = parent
	return a
end

-- { {time, value}, ... } as a NumberSequence.
function SeatFx.curve(points: { { number } }): NumberSequence
	local keys = {}
	for _, point in points do
		table.insert(keys, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keys)
end

-- Colours evenly spread from 0 to 1.
function SeatFx.colors(...: Color3): ColorSequence
	local list = { ... }
	if #list == 1 then
		return ColorSequence.new(list[1])
	end
	local keys = {}
	for i, color in list do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#list - 1), color))
	end
	return ColorSequence.new(keys)
end

function SeatFx.emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.LightInfluence = 0
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	return e
end

-- Height of the floor a seat stands on: where the feet of the map's own chair or sofa end.
-- (The map's rug and steps can't be found with a raycast.)
function SeatFx.floorOf(seat: BasePart): number
	local floor = math.huge
	for _, p in seat:GetDescendants() do
		if p:IsA("BasePart") then
			floor = math.min(floor, p.Position.Y - p.Size.Y / 2)
		end
	end
	return if floor < math.huge then floor else seat.Position.Y - 1.8
end

return SeatFx
