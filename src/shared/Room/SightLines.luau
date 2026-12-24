--!strict
-- How tall a chair may be before it blocks the room camera's view of the table.
-- Plain numbers only, so the unit tests can run it. The table is centred on the world
-- origin, as in every map; x and z are measured from there and y is height.

local SightLines = {}

export type Point = { x: number, y: number, z: number }
export type Table = {
	radius: number, -- what must stay in view: the felt and its rail
	ring: number, -- the circle the players sit on
	top: number, -- height of the felt
}

-- The highest y something at (x, z) may reach without covering the table, or nil when it
-- isn't in the way: beside the table, or on the far side of it.
function SightLines.maxHeight(camera: Point, at: { x: number, z: number }, tbl: Table): number?
	local dx, dz = at.x - camera.x, at.z - camera.z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance < 0.01 then
		return tbl.top
	end
	dx /= distance
	dz /= distance
	-- Where the line of sight comes closest to the middle of the table.
	local along = -(camera.x * dx + camera.z * dz)
	local missSquared = camera.x ^ 2 + camera.z ^ 2 - along * along
	if missSquared > tbl.ring ^ 2 or distance > along * 0.75 then
		return nil
	end
	-- Everything from here on must be visible: the near edge of the table, or for a line
	-- that only passes the table, the players next to it.
	local from = along
	if missSquared < tbl.radius ^ 2 then
		from = math.max(distance, along - math.sqrt(tbl.radius ^ 2 - missSquared))
	end
	return camera.y - (camera.y - tbl.top) * distance / from
end

return SightLines
