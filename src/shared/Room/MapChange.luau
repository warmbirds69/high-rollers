--!strict
-- What happens when the host or a mod asks for another map. Pure, unit-tested; the server's
-- MapSwitch carries it out. A map never changes under a running table game: it waits for
-- the game to end, and picking the current map again calls a waiting change off.

local MapChange = {}

export type State = {
	current: string, -- map (Config/Environments id) the room shows
	next: string?, -- map waiting for the game to end
	playing: boolean, -- a table game is running
	moving: boolean, -- a change is happening right now
}

export type Outcome = "Now" | "AfterGame" | "CallOff" | "Already" | "Waiting" | "Busy"

function MapChange.decide(state: State, wanted: string): Outcome
	if state.moving then
		return "Busy"
	end
	if wanted == state.current then
		return if state.next then "CallOff" else "Already"
	end
	if state.playing then
		return if wanted == state.next then "Waiting" else "AfterGame"
	end
	return "Now"
end

return table.freeze(MapChange)
