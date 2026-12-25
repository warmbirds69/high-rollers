--!strict
-- Small shared facts about what is on screen, so screens can make room for each other
-- without requiring each other.

local Value = require(script.Parent.Value)

-- True while the room bar sits in the top row, between the buttons there (a wide PC window).
local HeaderRaised = Value.new(false)

return table.freeze({
	HeaderRaised = HeaderRaised,
	-- Where the free part of the top row starts (X) and ends (Y), in screen pixels.
	TopRowFree = Value.new(Vector2.zero),
	-- How far down the first thing under the room bar starts, inside the Main layer.
	belowRoomBar = function(): number
		return if HeaderRaised:get() then 18 else 70
	end,
	-- Pixels the open chat column takes on the right (0 while it is closed).
	ChatWidth = Value.new(0),
	-- True while the move panel of a table game waits for you.
	MyTurn = Value.new(false),
	-- True while your own match strip takes the room bar's place (Dealer's Run, Hands Off).
	HideRoomHeader = Value.new(false),
})
