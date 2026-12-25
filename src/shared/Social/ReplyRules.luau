--!strict
-- Replies in the room chat. Pure, unit-tested.
-- What a reply answers is named by a key: a written message's MessageId, or "picture:<n>" for
-- a posted picture. Keys come from other clients, so they are only ever looked up among what
-- this client already shows; one that isn't found shows no quote.

local ReplyRules = {}

local PREFIX = "hr.reply:" -- TextChatMessage.Metadata of a reply

ReplyRules.MAX_KEY = 100 -- characters

-- Swiping a message to the left, in screen pixels.
ReplyRules.SWIPE_START = 10 -- less is a tap
ReplyRules.SWIPE_COMMIT = 44 -- letting go past this replies
ReplyRules.SWIPE_MAX = 64 -- the message follows the finger this far

function ReplyRules.pictureKey(number: number): string
	return string.format("picture:%d", number)
end

function ReplyRules.metadata(key: string): string
	return PREFIX .. key
end

-- The key in a message's metadata, or nil when it isn't a reply.
function ReplyRules.read(metadata: any): string?
	if type(metadata) ~= "string" or metadata:sub(1, #PREFIX) ~= PREFIX then
		return nil
	end
	local key = metadata:sub(#PREFIX + 1)
	return if key ~= "" and #key <= ReplyRules.MAX_KEY then key else nil
end

-- What a finger that moved this far is doing. "scroll" is anything but a swipe to the left.
function ReplyRules.gesture(dx: number, dy: number): "wait" | "swipe" | "scroll"
	if math.max(math.abs(dx), math.abs(dy)) < ReplyRules.SWIPE_START then
		return "wait"
	end
	return if dx < 0 and -dx > math.abs(dy) * 1.2 then "swipe" else "scroll"
end

return table.freeze(ReplyRules)
