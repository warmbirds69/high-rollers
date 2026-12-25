--!strict
-- Pictures on the backs of the Gold Deck, for players with both the VIP and the Pictures pass
-- (rules: Shared/Social/PictureRules, checks: PictureService). One picture for the whole deck,
-- so it can't mark a card. It is saved with the profile and shows in every room. Runs in both
-- places, so it can be picked on the menu screen too.
--
-- Each player gets the list of only the pictures they may see (Deck_Pictures); everyone else's
-- decks stay gold for them. Only the host can take someone else's picture off (not mods), which
-- holds until the room closes; the player can always take off their own. When the host turns pictures off for the room, none are sent.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardDecks = require(ReplicatedStorage.Shared.Config.CardDecks)
local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ChatAccess = require(script.Parent.ChatAccess)
local CosmeticsService = require(script.Parent.CosmeticsService)
local PassService = require(script.Parent.PassService)
local PictureService = require(script.Parent.PictureService)
local ProfileService = require(script.Parent.ProfileService)

type Result = { ok: boolean, message: string?, wait: number? }
type Shown = { userId: number, image: number }

local CardPictures = {}

local DECK = "cards_vipgold"

local setAt: { [number]: number } = {} -- kept when they leave: rejoining doesn't reset it
local busy: { [Player]: boolean } = {}
local takenOff: { [number]: boolean } = {} -- by the host, until the room closes
local round: { [Player]: number } = {} -- the newest list being made for each player

local function fail(message: string, wait: number?): Result
	return { ok = false, message = message, wait = wait }
end

-- Kept by RoomStateService; nil in the Lounge.
local function roomState(name: string): any
	local room = ReplicatedStorage:FindFirstChild("HR_Room")
	return if room then room:GetAttribute(name) else nil
end

local function turnedOff(): boolean
	return roomState(PictureRules.OFF_ATTRIBUTE) == true
end

-- nil = this player may have a picture on their cards here, otherwise why not.
local function problem(player: Player): string?
	if turnedOff() then
		return "The host turned pictures off in this room."
	elseif takenOff[player.UserId] then
		return "Your card picture was taken off in this room."
	elseif not Passes.owns(player, "vip") then
		return "You need the VIP pass for that."
	end
	return PictureService.problem(player)
end

local function pictureOf(player: Player): number
	local profile = ProfileService.get(player)
	return if profile and not problem(player) then profile.keepsakes.cardPicture else 0
end

-- Yields: Roblox is asked who may read whom.
local function send(viewer: Player)
	local mine = (round[viewer] or 0) + 1
	round[viewer] = mine
	local list: { Shown } = {}
	if PictureService.maySee(viewer) then
		local chats: boolean? = nil
		for _, owner in Players:GetPlayers() do
			if pictureOf(owner) == 0 then
				continue
			end
			if chats == nil then
				chats = ChatAccess.mayChat(viewer)
			end
			if ChatAccess.mayRead(viewer, chats == true, owner.UserId) then
				-- Read again: it may have been taken off meanwhile.
				local image = pictureOf(owner)
				if image ~= 0 then
					table.insert(list, { userId = owner.UserId, image = image })
				end
			end
		end
	end
	if viewer.Parent and round[viewer] == mine then
		NetServer.fire("Deck_Pictures", viewer, list)
	end
end

local function sendAll()
	for _, viewer in Players:GetPlayers() do
		task.spawn(send, viewer)
	end
end

-- `image`: 0 = back to the plain Gold Deck.
local function set(player: Player, image: number): Result
	local profile = ProfileService.get(player)
	if not profile then
		return fail("Your profile is still loading.")
	elseif image == 0 then
		profile.keepsakes.cardPicture = 0
		sendAll()
		return { ok = true }
	end
	local left = PictureRules.waitLeft(setAt[player.UserId], os.clock())
	if left > 0 then
		return fail(`You can change your card picture in {left} seconds.`, left)
	end
	local why = problem(player) or PictureService.check(image)
	if not why then
		why = problem(player) -- the check takes a moment
	end
	if why then
		return fail(why)
	elseif not ChatAccess.mayChat(player) then
		return fail("Your Roblox settings don't allow sharing pictures.")
	end
	setAt[player.UserId] = os.clock()
	profile.keepsakes.cardPicture = image
	-- The picture only shows on the Gold Deck, so that goes on with it.
	player:SetAttribute(CardDecks.ATTRIBUTE, DECK)
	CosmeticsService.setWornItem(player, "cards", DECK)
	Log.info("Picture", `{player.Name} put {image} on their cards`)
	sendAll()
	return { ok = true, wait = PictureRules.COOLDOWN }
end

local function remove(player: Player, userId: number): Result
	if userId == player.UserId then
		return set(player, 0) -- their own choice, so they may put one on again
	elseif roomState("HostUserId") ~= player.UserId then
		return fail("Only the host can take that picture off.")
	end
	takenOff[userId] = true
	Log.info("Picture", `{player.Name} took off the card picture of {userId}`)
	sendAll()
	return { ok = true }
end

function CardPictures.init()
	NetServer.handle("Deck_SetPicture", function(player: Player, image: number): Result
		if busy[player] then
			return fail("One moment, still saving the last one.")
		end
		busy[player] = true
		local ok, result = pcall(set, player, image)
		busy[player] = nil
		if not ok then
			Log.warn("Picture", `card picture failed: {result}`)
			return fail("That picture couldn't be used. Try again in a moment.")
		end
		return result
	end)
	NetServer.handle("Deck_RemovePicture", remove)
end

function CardPictures.start()
	local function onJoin(player: Player)
		-- Roblox's answer on whether they may share and see pictures comes a little later.
		player:GetAttributeChangedSignal(PictureRules.ALLOWED_ATTRIBUTE):Connect(sendAll)
		task.spawn(send, player)
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		round[player] = nil
	end)
	ProfileService.Loaded:Connect(sendAll)
	PassService.Granted:Connect(sendAll)
	local room = ReplicatedStorage:FindFirstChild("HR_Room")
	if room then
		room:GetAttributeChangedSignal(PictureRules.OFF_ATTRIBUTE):Connect(sendAll)
	end
end

return CardPictures
