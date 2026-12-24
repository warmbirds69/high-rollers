--!strict
-- Pure seating rules for a room: who sits where. No Roblox instances, so it is unit
-- tested with Lune (tests/unit/Seating.spec.luau). SeatService applies the results.
--
-- Rules:
--   * Every player always has exactly one spot: a table seat or an audience spot.
--   * On join: the host goes to the host seat when it is free; everyone else goes to the
--     first free audience spot, then to the first free table seat if the audience is full.
--   * The host seat is only ever given to the host. With no host, it stays empty.
--   * A spot holds one player; a player holds one spot.
--   * A table seat an AI player sits in is HELD: nobody is given it (join, Change seat,
--     host moves) until the AI player leaves it. Only a table game can put a player there,
--     when they take over that AI player's spot (joining the game).

export type Kind = "table" | "audience"
export type Spot = { kind: Kind, index: number }

export type State = {
	tableCount: number,
	audienceCount: number,
	hostSeat: number,
	table: { [number]: number }, -- seat index -> userId
	audience: { [number]: number }, -- spot index -> userId
	byUser: { [number]: Spot },
	held: { [number]: boolean }, -- table seats an AI player is sitting in
}

export type Reason = "Invalid" | "Taken" | "HostOnly" | "Full" | "SameSpot"

local Seating = {}

function Seating.new(tableCount: number, audienceCount: number, hostSeat: number): State
	assert(hostSeat >= 1 and hostSeat <= tableCount, "host seat must be a table seat")
	return {
		tableCount = tableCount,
		audienceCount = audienceCount,
		hostSeat = hostSeat,
		table = {},
		audience = {},
		byUser = {},
		held = {},
	}
end

local function slots(state: State, kind: Kind): ({ [number]: number }, number)
	if kind == "table" then
		return state.table, state.tableCount
	end
	return state.audience, state.audienceCount
end

function Seating.occupant(state: State, kind: Kind, index: number): number?
	local map = slots(state, kind)
	return map[index]
end

function Seating.spotOf(state: State, userId: number): Spot?
	return state.byUser[userId]
end

function Seating.counts(state: State): (number, number)
	local t, a = 0, 0
	for _ in state.table do
		t += 1
	end
	for _ in state.audience do
		a += 1
	end
	return t, a
end

local function place(state: State, userId: number, spot: Spot)
	Seating.release(state, userId)
	local map = slots(state, spot.kind)
	map[spot.index] = userId
	state.byUser[userId] = { kind = spot.kind, index = spot.index }
end

-- The table seats AI players sit in (all others free up).
function Seating.setHeld(state: State, seats: { number })
	table.clear(state.held)
	for _, index in seats do
		state.held[index] = true
	end
end

function Seating.isHeld(state: State, index: number): boolean
	return state.held[index] == true
end

local function firstFree(state: State, kind: Kind, skip: number?): number?
	local map, count = slots(state, kind)
	for i = 1, count do
		if map[i] == nil and i ~= skip and not (kind == "table" and state.held[i]) then
			return i
		end
	end
	return nil
end

-- Frees the player's spot (on leave). Returns the spot they had.
function Seating.release(state: State, userId: number): Spot?
	local spot = state.byUser[userId]
	if spot then
		local map = slots(state, spot.kind)
		map[spot.index] = nil
		state.byUser[userId] = nil
	end
	return spot
end

-- Seats a joining player. Returns nil only when every spot is taken.
function Seating.assignOnJoin(state: State, userId: number, isHost: boolean): Spot?
	local existing = state.byUser[userId]
	if existing then
		return existing
	end
	if isHost and state.table[state.hostSeat] == nil and not state.held[state.hostSeat] then
		place(state, userId, { kind = "table", index = state.hostSeat })
		return state.byUser[userId]
	end
	local a = firstFree(state, "audience")
	if a then
		place(state, userId, { kind = "audience", index = a })
		return state.byUser[userId]
	end
	local t = firstFree(state, "table", state.hostSeat)
	if t then
		place(state, userId, { kind = "table", index = t })
		return state.byUser[userId]
	end
	return nil
end

-- A player asks to move. index = nil means "any free spot of that kind".
-- Returns the new spot, or nil and the reason it was refused.
function Seating.request(
	state: State,
	userId: number,
	kind: Kind,
	index: number?,
	isHost: boolean,
	takeHeld: boolean? -- a table game moving a player into an AI player's seat
): (Spot?, Reason?)
	local _, count = slots(state, kind)
	local current = state.byUser[userId]

	if index == nil then
		if current and current.kind == kind then
			return nil, "SameSpot"
		end
		if
			kind == "table"
			and isHost
			and state.table[state.hostSeat] == nil
			and not state.held[state.hostSeat]
		then
			index = state.hostSeat
		else
			index = firstFree(state, kind, if kind == "table" then state.hostSeat else nil)
		end
		if index == nil then
			return nil, "Full"
		end
	end

	assert(index, "index resolved above")
	if index < 1 or index > count or index % 1 ~= 0 then
		return nil, "Invalid"
	end
	if current and current.kind == kind and current.index == index then
		return nil, "SameSpot"
	end
	if kind == "table" and index == state.hostSeat and not isHost then
		return nil, "HostOnly"
	end
	local map = slots(state, kind)
	if map[index] ~= nil then
		return nil, "Taken"
	end
	if kind == "table" and state.held[index] and not takeHeld then
		return nil, "Taken"
	end
	place(state, userId, { kind = kind, index = index })
	return state.byUser[userId], nil
end

-- Quick seat: which open table seat to give this player. From the audience, the host's own
-- seat for the host, else the first open one. Already at the table: the next open seat round
-- it. nil = nothing open. Seats AI players hold are never open.
function Seating.quick(state: State, userId: number, isHost: boolean): number?
	local current = state.byUser[userId]
	local from = if current and current.kind == "table" then current.index else 0
	local function open(index: number): boolean
		return state.table[index] == nil and not state.held[index] and (index ~= state.hostSeat or isHost)
	end
	if from == 0 and isHost and open(state.hostSeat) then
		return state.hostSeat
	end
	for step = 1, state.tableCount do
		local index = (from + step - 1) % state.tableCount + 1
		if open(index) then
			return index
		end
	end
	return nil
end

-- Spot <-> attribute string, e.g. "table:3" / "audience:12".
function Seating.encode(spot: Spot?): string
	if spot == nil then
		return ""
	end
	return `{spot.kind}:{spot.index}`
end

function Seating.decode(text: string): Spot?
	local kind, index = string.match(text, "^(%a+):(%d+)$")
	if (kind == "table" or kind == "audience") and index then
		return { kind = kind :: Kind, index = tonumber(index) :: number }
	end
	return nil
end

return Seating
