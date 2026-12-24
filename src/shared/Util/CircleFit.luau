--!strict
-- The middle of the circle that points lie on. Unlike their average, it doesn't move when
-- part of the circle is empty (a table has no seat on the dealer's side).

local CircleFit = {}

-- `points` are { x, z } pairs. Falls back to their average when they aren't on a circle
-- (fewer than 3, or all in a line).
function CircleFit.centre(points: { { number } }): (number, number)
	local n = #points
	assert(n > 0, "no points")
	local mx, mz = 0, 0
	for _, p in points do
		mx += p[1] / n
		mz += p[2] / n
	end
	-- Least squares (Kasa), measured from the average.
	local xx, zz, xz, xr, zr = 0, 0, 0, 0, 0
	for _, p in points do
		local x, z = p[1] - mx, p[2] - mz
		local r = x * x + z * z
		xx += x * x
		zz += z * z
		xz += x * z
		xr += x * r
		zr += z * r
	end
	local size = xx + zz
	local det = xx * zz - xz * xz
	if n < 3 or det < size * size * 1e-4 then
		return mx, mz
	end
	return mx + (xr * zz - zr * xz) / (2 * det), mz + (zr * xx - xr * xz) / (2 * det)
end

return CircleFit
