--!strict
-- Where a table game goes in a map, worked out from the map's own markers so every game
-- fits every table without per-map numbers:
--   Markers/CardArea_1..n  each seat's place on the table. They lie on a circle round
--                          the table's middle, their tops are the table top, and the free space
--                          inside them is how big a game may be.
--   Markers/GameSpot       optional: a part lying where the game should go instead (its top
--                          is the surface, its shorter side the diameter), for odd tables.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CircleFit = require(ReplicatedStorage.Shared.Util.CircleFit)

local TableSpot = {}

export type Spot = {
	centre: CFrame, -- on the table top
	radius: number, -- free space around it
}

-- Studs left clear in front of everyone's cards. Small, so a game covers any ring drawn on
-- the felt inside the cards: next to a ring even a centred wheel looks off at an angle.
local MARGIN = 0.28

function TableSpot.find(map: Instance): Spot?
	local markers = map:FindFirstChild("Markers")
	if not markers then
		return nil
	end
	local own = markers:FindFirstChild("GameSpot")
	if own and own:IsA("BasePart") then
		return {
			centre = own.CFrame * CFrame.new(0, own.Size.Y / 2, 0),
			radius = math.min(own.Size.X, own.Size.Z) / 2,
		}
	end
	local areas: { BasePart } = {}
	local points = {}
	local height = 0
	for _, child in markers:GetChildren() do
		if child:IsA("BasePart") and string.match(child.Name, "^CardArea_%d+$") then
			table.insert(areas, child)
			table.insert(points, { child.Position.X, child.Position.Z })
			height += child.Position.Y + child.Size.Y / 2
		end
	end
	if #areas == 0 then
		return nil
	end
	local x, z = CircleFit.centre(points)
	local centre = Vector3.new(x, height / #areas, z)
	local radius = math.huge
	for _, area in areas do
		local flat = (area.Position - centre) * Vector3.new(1, 0, 1)
		radius = math.min(radius, flat.Magnitude - area.Size.Z / 2 - MARGIN)
	end
	return { centre = CFrame.new(centre), radius = math.max(radius, 1) }
end

return TableSpot
