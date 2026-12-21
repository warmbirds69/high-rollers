--!strict
-- Who the room camera shows, decided once on the server so everyone sees the same cut.
-- Pure, unit-tested with Lune.
--
--   * Nobody talking: the wide room view (focus = nil).
--   * Someone talks: cut to them (loudest first).
--   * A shot is held at least MIN_SHOT seconds.
--   * When the person on screen goes quiet and someone else talks, cut to them.
--   * Two people talking over each other: alternate, but only every OVERLAP_SWITCH s.
--   * After RETURN_DELAY s of quiet, back to the room view.
--   * Chat fallback: a chat message gets a short shot when nobody is talking.

local CameraRules = {}

CameraRules.MIN_SHOT = 3
CameraRules.OVERLAP_SWITCH = 6
CameraRules.RETURN_DELAY = 3
CameraRules.SPEAK_TIMEOUT = 1.5 -- a speaker report older than this counts as silence

export type State = {
	focus: number?,
	shotStart: number,
	quietSince: number?,
}

function CameraRules.new(): State
	return { focus = nil, shotStart = 0, quietSince = nil }
end

local function loudest(speakers: { [number]: number }): number?
	local best, bestLevel = nil, -1
	for userId, level in speakers do
		if level > bestLevel or (level == bestLevel and best ~= nil and userId < best) then
			best, bestLevel = userId, level
		end
	end
	return best
end

-- speakers: userId -> current level (0..1) of everyone talking right now.
-- Returns the new state (the input is not changed).
function CameraRules.step(state: State, speakers: { [number]: number }, now: number): State
	local nextState = table.clone(state)
	local speaker = loudest(speakers)
	local held = now - state.shotStart

	if speaker then
		nextState.quietSince = nil
		local focusQuiet = state.focus ~= nil and speakers[state.focus] == nil
		local switch = state.focus == nil
			or (speaker ~= state.focus and focusQuiet and held >= CameraRules.MIN_SHOT)
			or (speaker ~= state.focus and held >= CameraRules.OVERLAP_SWITCH)
		if switch then
			nextState.focus, nextState.shotStart = speaker, now
		end
		return nextState
	end

	if state.focus ~= nil then
		local quietSince = state.quietSince or now
		nextState.quietSince = quietSince
		if now - quietSince >= CameraRules.RETURN_DELAY and held >= CameraRules.MIN_SHOT then
			nextState.focus, nextState.quietSince = nil, nil
		end
	end
	return nextState
end

-- A chat message from userId. Only used when nobody is talking on voice.
function CameraRules.chat(state: State, speakers: { [number]: number }, userId: number, now: number): State
	if next(speakers) ~= nil then
		return state
	end
	if state.focus ~= nil and state.focus ~= userId and now - state.shotStart < CameraRules.MIN_SHOT then
		return state
	end
	return {
		focus = userId,
		shotStart = if state.focus == userId then state.shotStart else now,
		quietSince = now,
	}
end

-- Forget someone who left or was muted.
function CameraRules.drop(state: State, userId: number): State
	if state.focus ~= userId then
		return state
	end
	return { focus = nil, shotStart = state.shotStart, quietSince = nil }
end

return table.freeze(CameraRules)
