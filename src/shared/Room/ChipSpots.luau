--!strict
-- Where a player's match chips stand on the felt: two columns in the gap beside their card
-- area. Plain numbers, so the unit tests can check that no stack touches the dealer's trays,
-- the card areas or another stack. Seat space: x to the player's right, z away from the
-- middle of the table, both from the middle of their card area.

local ChipSpots = {}

ChipSpots.COLUMN = 10 -- chips in a column; only a stack over two full columns grows higher
ChipSpots.PLACES = table.freeze({
	table.freeze({ x = 1.62, z = -0.28 }),
	table.freeze({ x = 1.72, z = 0.55 }),
})
-- The dealer's trays reach this far round the table from him (degrees), plus a chip's width.
ChipSpots.DEALER_CLEAR = 30

type Flat = { x: number, z: number }

-- Which side of the cards: 1 = the player's right, -1 = left, for the seat whose right-hand
-- gap is where the dealer's tray stands. Points are measured from the middle of the table.
function ChipSpots.side(right: Flat, dealer: Flat?): number
	if not dealer then
		return 1
	end
	local dot = right.x * dealer.x + right.z * dealer.z
	local lengths = math.sqrt((right.x ^ 2 + right.z ^ 2) * (dealer.x ^ 2 + dealer.z ^ 2))
	if lengths < 0.01 then
		return 1
	end
	return if math.deg(math.acos(math.clamp(dot / lengths, -1, 1))) < ChipSpots.DEALER_CLEAR then -1 else 1
end

-- Chip `n` of a stack: which place it stands on, and how many chips are under it.
function ChipSpots.slot(n: number): (number, number)
	local places = #ChipSpots.PLACES
	local full = places * ChipSpots.COLUMN
	if n <= full then
		return math.floor((n - 1) / ChipSpots.COLUMN) + 1, (n - 1) % ChipSpots.COLUMN
	end
	return (n - 1) % places + 1, ChipSpots.COLUMN + math.floor((n - full - 1) / places)
end

return ChipSpots
