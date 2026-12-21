--!strict
-- Host moderation actions in a room, and who may use them. Pure, unit-tested.
-- The server checks every request with HostActions.check before doing anything.

local HostActions = {}

export type Action =
	"chatMute"
	| "chatUnmute"
	| "voiceMute"
	| "voiceUnmute"
	| "moveSeat"
	| "toAudience"
	| "remove"

HostActions.ALL = table.freeze({
	"chatMute",
	"chatUnmute",
	"voiceMute",
	"voiceUnmute",
	"moveSeat", -- needs a table seat number
	"toAudience",
	"remove",
} :: { Action })

-- What the target is told (nil = no notice).
HostActions.NOTICE = table.freeze({
	chatMute = "The host muted you in chat.",
	chatUnmute = "The host unmuted you in chat.",
	voiceMute = "The host muted your voice in this room.",
	voiceUnmute = "The host unmuted your voice.",
	moveSeat = "The host moved you to another seat.",
	toAudience = "The host moved you to the audience.",
	remove = "The host removed you from the room.",
} :: { [Action]: string })

export type Reason = "NotHost" | "Self" | "Host" | "NotHere"

-- actorId: who asks; hostId: the room's host; targetPresent: target is in this server.
function HostActions.check(
	actorId: number,
	hostId: number,
	targetId: number,
	targetPresent: boolean
): (boolean, Reason?)
	if hostId == 0 or actorId ~= hostId then
		return false, "NotHost"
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

HostActions.REASON_TEXT = table.freeze({
	NotHost = "Only the host can do that.",
	Self = "You can't do that to yourself.",
	Host = "You can't do that to the host.",
	NotHere = "That player isn't in the room any more.",
} :: { [Reason]: string })

return table.freeze(HostActions)
