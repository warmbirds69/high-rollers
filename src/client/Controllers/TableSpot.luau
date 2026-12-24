--!strict
-- Where a table game goes in a map, worked out from the map's own markers so every game
-- fits every table without per-map numbers:
--   Markers/CardArea_1..n  each seat's place on the table. Their middle is the table's
--                          middle, their tops are the table top, and the free space
--                          inside them is how big a game may be.
--   Markers/GameSpot       optional: a part lying where the game should go instead (its top
--                          is the surface, its shorter side the diameter), for odd tables.

local TableSpot = {}

export type Spot = {
	centre: CFrame, -- on the table top
	radius: number, -- free space around it
}

local MARGIN = 0.75 -- studs left clear in front of everyone's cards and chips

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
	local sum = Vector3.zero
	for _, child in markers:GetChildren() do
		if child:IsA("BasePart") and string.match(child.Name, "^CardArea_%d+$") then
			table.insert(areas, child)
			sum += child.Position + Vector3.new(0, child.Size.Y / 2, 0)
		end
	end
	if #areas == 0 then
		return nil
	end
	local centre = sum / #areas
	local radius = math.huge
	for _, area in areas do
		local flat = (area.Position - centre) * Vector3.new(1, 0, 1)
		radius = math.min(radius, flat.Magnitude - area.Size.Z / 2 - MARGIN)
	end
	return { centre = CFrame.new(centre), radius = math.max(radius, 1) }
end

return TableSpot
