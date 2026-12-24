--!strict
-- Small shared facts about what is on screen, so screens can make room for each other
-- without requiring each other.

local Value = require(script.Parent.Value)

return table.freeze({
	-- Pixels the open chat column takes on the right (0 while it is closed).
	ChatWidth = Value.new(0),
	-- True while the chat is open, on phones too (there it lies over the game: ChatWidth is 0).
	ChatOpen = Value.new(false),
	-- True while the move panel of a table game waits for you.
	MyTurn = Value.new(false),
	-- True while your own match strip takes the room bar's place (Stop the Ball).
	HideRoomHeader = Value.new(false),
})
