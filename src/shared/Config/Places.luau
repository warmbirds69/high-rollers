--!strict
-- Place and universe identifiers for HIGH ROLLERS.
-- These are public identifiers (they appear in game URLs), not secrets.

local Places = {}

Places.UniverseId = 10791992349
Places.LoungePlaceId = 99768552237245
Places.RoomPlaceId = 109220978883093

export type PlaceKind = "Lounge" | "Room" | "Unknown"

-- Returns which HIGH ROLLERS place the given place id belongs to.
function Places.kindOf(placeId: number): PlaceKind
	if placeId == Places.LoungePlaceId then
		return "Lounge"
	elseif placeId == Places.RoomPlaceId then
		return "Room"
	end
	return "Unknown"
end

return table.freeze(Places)
