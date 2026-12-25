--!strict
-- Whether players may write to, and read, each other (Roblox's own settings: parental
-- controls, age checks, blocks). Unknown counts as no. Studio has no such settings.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local ChatAccess = {}

local isStudio = RunService:IsStudio()

function ChatAccess.mayChat(player: Player): boolean
	if isStudio then
		return true
	end
	local ok, allowed = pcall(TextChatService.CanUserChatAsync, TextChatService, player.UserId)
	return ok and allowed == true
end

-- Whether `viewer` may read what `writer` posts. Roblox can only compare two players who are
-- both here; text by anyone else was filtered for everyone.
function ChatAccess.mayRead(viewer: Player, viewerChats: boolean, writer: number): boolean
	if writer == viewer.UserId then
		return true
	elseif not viewerChats then
		return false
	elseif isStudio or not Players:GetPlayerByUserId(writer) then
		return true
	end
	local ok, allowed = pcall(TextChatService.CanUsersChatAsync, TextChatService, writer, viewer.UserId)
	return ok and allowed == true
end

return ChatAccess
