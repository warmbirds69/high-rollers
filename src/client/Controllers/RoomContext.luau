--!strict
-- What the client knows about the room it is in: the map's seats and the host seat.
-- Filled by RoomController once the map has loaded; nil in the Lounge.

local Signal = require(game:GetService("ReplicatedStorage").Shared.Util.Signal)

export type Context = {
	folder: Instance, -- ReplicatedStorage.HR_Room
	tableSeats: { BasePart },
	audienceSpots: { BasePart },
	hostSeat: number,
}

local RoomContext = {}

RoomContext.Ready = Signal.new() :: Signal.Signal<Context>

local current: Context? = nil

function RoomContext.get(): Context?
	return current
end

function RoomContext.set(context: Context)
	current = context
	RoomContext.Ready:Fire(context)
end

function RoomContext.occupant(seat: BasePart): number
	local id = seat:GetAttribute("HR_OccupantUserId")
	return if type(id) == "number" then id else 0
end

function RoomContext.hostUserId(): number
	local context = current
	local id = context and context.folder:GetAttribute("HostUserId")
	return if type(id) == "number" then id else 0
end

function RoomContext.isMod(player: Player): boolean
	return player:GetAttribute("HR_Mod") == true
end

-- The host and the mods: the only people who can change seats.
function RoomContext.isStaff(player: Player): boolean
	local hostId = RoomContext.hostUserId()
	return (hostId ~= 0 and player.UserId == hostId) or RoomContext.isMod(player)
end

return RoomContext
