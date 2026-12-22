--!strict
-- Which card game (if any) is running at the room's table. Only one at a time:
-- each game service claims the table when a match starts and releases it at the end.

local TableGame = {}

local current: string? = nil

function TableGame.current(): string?
	return current
end

-- true when `name` now holds the table (it was free, or already theirs).
function TableGame.claim(name: string): boolean
	if current and current ~= name then
		return false
	end
	current = name
	return true
end

function TableGame.release(name: string)
	if current == name then
		current = nil
	end
end

return TableGame
