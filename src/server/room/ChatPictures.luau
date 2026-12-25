--!strict
-- Pictures in the room chat (rules: Shared/Social/PictureRules). The server checks the pass,
-- the asset and the minute, then sends the picture to each player who may see it. Nothing is
-- stored: like the chat, it is gone for anyone who joins later.
-- The host can turn pictures off for the room (HR_Room attribute PicturesOff).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ChatAccess = require(script.Parent.Parent.Common.ChatAccess)
local PictureService = require(script.Parent.Parent.Common.PictureService)
local RoomStateService = require(script.Parent.RoomStateService)

type Result = { ok: boolean, message: string?, wait: number? }

local ChatPictures = {}

local MAX_POSTED = 200 -- pictures the server remembers for removing; clients keep fewer rows

local sentAt: { [number]: number } = {} -- kept when they leave: rejoining doesn't reset it
local busy: { [Player]: boolean } = {}
local posters: { [number]: number } = {} -- picture number -> UserId
local count = 0

local function fail(message: string, wait: number?): Result
	return { ok = false, message = message, wait = wait }
end

-- Why this player can't post right now, apart from the picture itself.
local function refusal(player: Player): string?
	local room = ReplicatedStorage:FindFirstChild("HR_Room")
	if room and room:GetAttribute(PictureRules.OFF_ATTRIBUTE) == true then
		return "The host turned pictures off in this room."
	elseif player:GetAttribute("HR_ChatMuted") == true then
		return "You're muted in chat."
	end
	return PictureService.problem(player)
end

local function show(player: Player, image: number, reply: string?)
	count += 1
	local number = count
	posters[number] = player.UserId
	posters[number - MAX_POSTED] = nil
	for _, viewer in Players:GetPlayers() do
		if PictureService.maySee(viewer) then
			task.spawn(function()
				local readable = ChatAccess.mayRead(viewer, ChatAccess.mayChat(viewer), player.UserId)
				-- It may have been taken back while Roblox was answering.
				if readable and viewer.Parent and posters[number] then
					NetServer.fire("Picture_Show", viewer, {
						number = number,
						by = player.UserId,
						display = player.DisplayName,
						image = image,
						reply = reply,
					})
				end
			end)
		end
	end
	Log.info("Picture", `{player.Name} posted {image} in chat`)
end

local function send(player: Player, image: number, reply: string?): Result
	local left = PictureRules.waitLeft(sentAt[player.UserId], os.clock())
	if left > 0 then
		return fail(`You can send another picture in {left} seconds.`, left)
	end
	local problem = refusal(player) or PictureService.check(image)
	if problem then
		return fail(problem)
	elseif not ChatAccess.mayChat(player) then
		return fail("Your Roblox settings don't allow chat.")
	end
	problem = refusal(player) -- the checks take a moment
	if problem then
		return fail(problem)
	end
	sentAt[player.UserId] = os.clock()
	show(player, image, reply)
	return { ok = true, wait = PictureRules.COOLDOWN }
end

local function remove(player: Player, number: number): Result
	local poster = posters[number]
	if not poster then
		return fail("That picture is already gone.")
	end
	local isMod = player:GetAttribute("HR_Mod") == true
	if not PictureRules.mayRemove(player.UserId, isMod, RoomStateService.hostUserId(), poster) then
		return fail("You can't remove that picture.")
	end
	posters[number] = nil
	NetServer.fireAll("Picture_Gone", number)
	return { ok = true }
end

function ChatPictures.init()
	NetServer.handle("Picture_Send", function(player: Player, image: number, reply: string?): Result
		if busy[player] then
			return fail("One moment, still sending the last one.")
		end
		busy[player] = true
		local ok, result = pcall(send, player, image, reply)
		busy[player] = nil
		if not ok then
			Log.warn("Picture", `send failed: {result}`)
			return fail("That picture couldn't be sent. Try again in a moment.")
		end
		return result
	end)
	NetServer.handle("Picture_Remove", remove)
end

function ChatPictures.start()
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
end

return ChatPictures
