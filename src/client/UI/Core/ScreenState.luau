--!strict
-- Small shared facts about what is on screen, so screens can make room for each other
-- without requiring each other.

local Value = require(script.Parent.Value)

return table.freeze({
	-- Pixels the open chat column takes on the right (0 while it is closed).
	ChatWidth = Value.new(0),
	-- True while the move panel of a table game waits for you.
	MyTurn = Value.new(false),
})
