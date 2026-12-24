--!strict
-- What hangs over the table, for games whose camera looks down on it. The camera has to stay
-- under the ceiling; lamps would come between it and the table, so a game hides them (on this
-- screen only) while its camera is up there.

local TableLamps = {}

export type Lamps = {
	ceiling: number, -- the highest the camera may go
	show: (shown: boolean) -> (),
}

-- `centre` is on the table top; `reach` is how far from it the camera looks straight down.
function TableLamps.find(map: Instance, centre: Vector3, reach: number): Lamps
	local ceiling = centre.Y + 60
	local lamps: { BasePart } = {}
	for _, part in map:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local at, size = part.CFrame, part.Size / 2
			local function half(axis: Vector3): number
				return math.abs(at.RightVector:Dot(axis)) * size.X
					+ math.abs(at.UpVector:Dot(axis)) * size.Y
					+ math.abs(at.LookVector:Dot(axis)) * size.Z
			end
			local low = at.Y - half(Vector3.yAxis)
			local x, z = half(Vector3.xAxis), half(Vector3.zAxis)
			if
				low > centre.Y + 5
				and math.abs(at.X - centre.X) < x + reach
				and math.abs(at.Z - centre.Z) < z + reach
			then
				if math.max(x, z) < reach * 1.5 then
					table.insert(lamps, part)
				else
					ceiling = math.min(ceiling, low - 0.3)
				end
			end
		end
	end
	return {
		ceiling = ceiling,
		show = function(shown)
			for _, part in lamps do
				part.LocalTransparencyModifier = if shown then 0 else 1
			end
		end,
	}
end

return TableLamps
