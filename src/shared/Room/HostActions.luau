--!strict
-- Who runs a room and what they may do. Pure, unit-tested.
--   Host: everything below, on anyone else in the room.
--   Mods: people the host picked for this visit. They do what the host does, except making
--         or removing mods and kicking and banning, and never to the host.
--   Everyone else: no seat changes at all. In the audience they can raise a hand.
-- The server checks every request with HostActions.check before doing anything.

local HostActions = {}

export type Action =
	"chatMute"
	| "chatUnmute"
	| "voiceMute"
	| "voiceUnmute"
	| "moveSeat"
	| "toAudience"
	| "modAdd"
	| "modRemove"
	| "kick"
	| "ban"

HostActions.ALL = table.freeze({
	"chatMute",
	"chatUnmute",
	"voiceMute",
	"voiceUnmute",
	"moveSeat", -- with a table seat number, or without one for any open seat
	"toAudience",
	"modAdd",
	"modRemove",
	"kick", -- out of the room, may come back
	"ban", -- out, and kept out until the room closes
} :: { Action })

local HOST_ONLY: { [string]: boolean } = { modAdd = true, modRemove = true, kick = true, ban = true }

-- What the target is told. SeatService tells people about their own seat changes.
-- kind picks the notice's icon and colour (client Toast).
export type Notice = { text: string, kind: "info" | "mod" | "unseated" }
HostActions.NOTICE = table.freeze({
	chatMute = { text = "You were muted in chat.", kind = "info" },
	chatUnmute = { text = "You can chat again.", kind = "info" },
	voiceMute = { text = "Your voice was muted in this room.", kind = "info" },
	voiceUnmute = { text = "Your voice is on again.", kind = "info" },
	modAdd = { text = "You're now a mod in this room.", kind = "mod" },
	modRemove = { text = "You're no longer a mod in this room.", kind = "info" },
	kick = { text = "You were kicked from this room.", kind = "unseated" },
	ban = { text = "You were banned from this room.", kind = "unseated" },
} :: { [string]: Notice })

-- The line everyone sees in chat ({by} did it to {who}). Other actions say nothing.
local CHAT_LINE: { [string]: string } = {
	chatMute = "%s muted %s in chat",
	chatUnmute = "%s unmuted %s in chat",
	voiceMute = "%s muted %s's voice",
	voiceUnmute = "%s unmuted %s's voice",
	kick = "%s kicked %s from the room",
	ban = "%s banned %s from the room",
}

function HostActions.chatLine(action: string, by: string, who: string): string?
	local line = CHAT_LINE[action]
	return if line then string.format(line, by, who) else nil
end

export type Reason = "NotHost" | "NotStaff" | "Self" | "Host" | "NotHere"

function HostActions.isHostOnly(action: string): boolean
	return HOST_ONLY[action] == true
end

-- actorId: who asks; actorIsMod: they're one of the mods; hostId: the room's host;
-- targetPresent: target is in this server.
function HostActions.check(
	action: Action,
	actorId: number,
	actorIsMod: boolean,
	hostId: number,
	targetId: number,
	targetPresent: boolean
): (boolean, Reason?)
	local isHost = hostId ~= 0 and actorId == hostId
	if not isHost then
		if not actorIsMod then
			return false, "NotStaff"
		end
		if HOST_ONLY[action] then
			return false, "NotHost"
		end
	end
	if targetId == actorId then
		return false, "Self"
	end
	if targetId == hostId then
		return false, "Host"
	end
	if not targetPresent then
		return false, "NotHere"
	end
	return true, nil
end

export type Candidate = {
	userId: number,
	joined: number, -- order they came into the room (lower = here longer)
	mod: number?, -- order they were made a mod (nil = not a mod)
	muted: boolean?, -- muted by the host or a mod
}

-- The host left: the first mod takes over, or with no mods whoever has been in the room
-- longest. Someone muted only gets it when nobody else is left.
function HostActions.nextHost(people: { Candidate }): number?
	local best: Candidate? = nil
	local function before(a: Candidate, b: Candidate): boolean
		if (a.muted == true) ~= (b.muted == true) then
			return b.muted == true
		end
		if a.mod and b.mod then
			return a.mod < b.mod
		end
		if a.mod or b.mod then
			return a.mod ~= nil
		end
		return a.joined < b.joined
	end
	for _, person in people do
		if not best or before(person, best) then
			best = person
		end
	end
	return if best then best.userId else nil
end

HostActions.REASON_TEXT = table.freeze({
	NotStaff = "Only the host and mods can do that.",
	NotHost = "Only the host can do that.",
	Self = "You can't do that to yourself.",
	Host = "You can't do that to the host.",
	NotHere = "That player isn't in the room any more.",
} :: { [Reason]: string })

return table.freeze(HostActions)
