--!strict
-- Rules for pictures players post in the room chat and in profile comments. Pure, unit-tested.
-- A picture is always one already on Roblox (an Image or a Decal), named by its asset id, so
-- it has been through Roblox's own moderation. Nothing is ever uploaded here.
--
-- One picture a minute per player: Roblox counts anything faster than that as chat, and chat
-- has to go through TextChatService, which carries only text.

local PictureRules = {}

PictureRules.COOLDOWN = 60
PictureRules.PASS = "pictures" -- Config/Passes
-- Player attribute: Roblox lets this player share and see players' pictures (PolicyService).
PictureRules.ALLOWED_ATTRIBUTE = "HR_PicturesOk"
-- HR_Room attribute: the host turned pictures in the chat off.
PictureRules.OFF_ATTRIBUTE = "PicturesOff"
PictureRules.MAX_ID = 1e15

local TYPES: { [number]: boolean } = { [1] = true, [13] = true } -- Image, Decal

function PictureRules.isPictureType(assetTypeId: any): boolean
	return type(assetTypeId) == "number" and TYPES[assetTypeId] == true
end

local function toId(digits: string?): number?
	local id = if digits and #digits <= 16 then tonumber(digits) else nil
	return if id and id >= 1 and id <= PictureRules.MAX_ID then id else nil
end

-- Reads an id, or a Roblox link or content string that holds one. nil = no id in it.
function PictureRules.parse(text: string): number?
	local value = text:gsub("%s", "")
	if value:match("^%d+$") then
		return toId(value)
	end
	return toId(
		value:match("^rbxassetid://(%d+)$")
			or value:match("roblox%.com/.-[?&]id=(%d+)")
			or value:match("roblox%.com/.-/(%d+)")
	)
end

-- Roblox's own thumbnail of the picture: works for Images and Decals alike, and shows
-- Roblox's placeholder instead of one that was taken down.
function PictureRules.thumb(id: number, small: boolean?): string
	local px = if small then 150 else 420
	return `rbxthumb://type=Asset&id={string.format("%d", id)}&w={px}&h={px}`
end

function PictureRules.waitLeft(sentAt: number?, now: number): number
	if not sentAt then
		return 0
	end
	return math.clamp(math.ceil(sentAt + PictureRules.COOLDOWN - now), 0, PictureRules.COOLDOWN)
end

-- Who may take a picture out of the chat: whoever posted it, the host, and mods (but not
-- the host's own).
function PictureRules.mayRemove(actor: number, actorIsMod: boolean, host: number, poster: number): boolean
	return actor == poster or (host ~= 0 and actor == host) or (actorIsMod and poster ~= host)
end

return table.freeze(PictureRules)
