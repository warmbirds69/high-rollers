--!strict
-- The Table Chips shop in this room (Config/SessionShop). Every rule is checked here:
-- the price against the chip balance (ChipService), owning an item once, cooldowns,
-- one-per-room items, drink chugs.
--   * Seats, nameplates, auras and entrances are bought once and kept for good, in the
--     profile (CosmeticsService), and worn in every server.
--   * Drinks hold `sips` chugs (Shop_Sip); finished, they can be bought again. One drink
--     at a time: a new drink replaces the one in your hand.
--   * A round (Shop_Round) is one drink for everyone at the table, drunk on the spot: every
--     client plays it from Shop_RoundPoured. Chugs and toasts wait until it's over.
--   * Unique items (Royal Throne): one on show per room; the wearer's name is published on
--     ReplicatedStorage.HR_Room as attribute "Taken_<itemId>".
--   * "uses" items (emotes) are packs of plays; Shop_Use spends one and
--     plays it for everyone with Shop_Effect. Plays left are saved
--     (profile.emotePlays) and shown in attribute HR_ShopUses.
--   * Entrances play (Shop_Effect) each time the player takes a table seat.
-- Worn items are Player attributes (SessionShop.ATTRIBUTE), drawn by every client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local ProfileSchema = require(ReplicatedStorage.Shared.Data.ProfileSchema)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ProfileService = require(script.Parent.Parent.Common.ProfileService)
local CosmeticsService = require(script.Parent.Parent.Common.CosmeticsService)
local ChipService = require(script.Parent.ChipService)
local SeatService = require(script.Parent.SeatService)

local SessionShopService = {}

type Result = { ok: boolean, message: string? }

local STILL_LOADING = "Your chips are still loading. Try again in a moment."

local WHEEL_KEY = "wheel" -- in lastUsed: the last emote of any kind
local lastUsed: { [Player]: { [string]: number } } = {}

local function publishUses(player: Player, profile: ProfileSchema.Profile)
	player:SetAttribute(SessionShop.USES_ATTRIBUTE, SessionShop.encodeUses(profile.emotePlays))
end

local function hasNeed(player: Player, item: SessionShop.Item): boolean
	if not item.needs then
		return true
	end
	local attribute = SessionShop.ATTRIBUTE[item.needs]
	return attribute ~= nil and player:GetAttribute(attribute) ~= nil
end

local function roomFolder(): Instance?
	return ReplicatedStorage:FindFirstChild("HR_Room")
end

-- Who in this room wears a unique item (`besides` = not counting this player).
local function wearerOf(item: SessionShop.Item, besides: Player?): Player?
	local attribute = SessionShop.ATTRIBUTE[item.category]
	for _, player in Players:GetPlayers() do
		if player ~= besides and player:GetAttribute(attribute) == item.id then
			return player
		end
	end
	return nil
end

local function publishUnique(leaving: Player?)
	local folder = roomFolder()
	if not folder then
		return
	end
	for _, item in SessionShop.items do
		if item.unique then
			local wearer = wearerOf(item, leaving)
			folder:SetAttribute(`Taken_{item.id}`, if wearer then wearer.DisplayName else nil)
		end
	end
end

local function takenMessage(item: SessionShop.Item, player: Player): string?
	local wearer = if item.unique then wearerOf(item, player) else nil
	return if wearer
		then `{wearer.DisplayName} has the {item.name} in this room. Only one at a time.`
		else nil
end

local function wear(player: Player, item: SessionShop.Item)
	local attribute = SessionShop.ATTRIBUTE[item.category]
	if attribute then
		player:SetAttribute(attribute, item.id)
		if item.kind == "keep" then
			CosmeticsService.setWornItem(player, item.category, item.id)
		end
	end
end

local function entranceOf(player: Player): string?
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.entrance))
	if item and CosmeticsService.ownsItem(player, item.id) then
		return item.id
	end
	return nil
end

local function playEntrance(player: Player)
	local id = entranceOf(player)
	if id then
		NetServer.fireAll("Shop_Effect", player.UserId, id)
	end
end

-- The drink each player bought and the chugs left in it. One at a time; it stays theirs
-- while they put it away (HR_DrinkBought = its id, HR_DrinkSips = chugs left).
local drinks: { [Player]: { id: string, sips: number } } = {}

local function pourDrink(player: Player, item: SessionShop.Item)
	local drink = { id = item.id, sips = item.sips or 1 }
	drinks[player] = drink
	player:SetAttribute(SessionShop.SIPS_ATTRIBUTE, drink.sips)
	player:SetAttribute(SessionShop.DRINK_ATTRIBUTE, drink.id)
end

local function finishDrink(player: Player)
	drinks[player] = nil
	player:SetAttribute(SessionShop.SIPS_ATTRIBUTE, nil)
	player:SetAttribute(SessionShop.DRINK_ATTRIBUTE, nil)
	player:SetAttribute(SessionShop.ATTRIBUTE.drink, nil)
end

-- Bought items, or the drink they haven't finished.
local function owns(player: Player, item: SessionShop.Item): boolean
	if item.kind == "sips" then
		local drink = drinks[player]
		return drink ~= nil and drink.id == item.id
	end
	return CosmeticsService.ownsItem(player, item.id)
end

local function buy(player: Player, request: { itemId: string }): Result
	local item = SessionShop.get(request.itemId)
	local profile = ProfileService.get(player)
	if not profile then
		return { ok = false, message = STILL_LOADING }
	end
	local taken = item and takenMessage(item, player)
	local owned = item ~= nil and owns(player, item)
	local ok, reason, price =
		SessionShop.check(item, ChipService.balance(player), owned, { taken = taken ~= nil })
	if not ok or not item or not price then
		local message = SessionShop.REFUSAL_TEXT[reason or "Unknown"]
		if reason == "TooPoor" and price then
			message = `You need {ChipRules.format(price - ChipService.balance(player))} more chips.`
		elseif reason == "Taken" and taken then
			message = taken
		end
		return { ok = false, message = message }
	end
	if not ChipService.spend(player, price) then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.TooPoor }
	end
	Log.info("Shop", `{player.Name} bought {item.id} for {price}`)

	if item.kind == "uses" then
		profile.emotePlays[item.id] = (profile.emotePlays[item.id] or 0) + (item.uses or 1)
		publishUses(player, profile)
		NetServer.fireAll("Shop_Announce", `{player.DisplayName} picked up {item.uses or 1} {item.name}`)
		return { ok = true }
	end
	if item.kind == "sips" then
		-- One drink at a time: the new one replaces the old one.
		finishDrink(player)
		pourDrink(player, item)
	else
		CosmeticsService.addItem(player, item.id)
	end
	wear(player, item)
	local verb = if item.category == "seat"
		then "took"
		elseif item.category == "drink" then "ordered"
		else "bought"
	NetServer.fireAll("Shop_Announce", `{player.DisplayName} {verb} the {item.name}`)
	if item.category == "entrance" then
		playEntrance(player) -- a first look straight away
	end
	return { ok = true }
end

-- A round for the table: os.clock() of the last one in this room.
local lastRound: number? = nil

local function seatedCount(): number
	local count = 0
	for i = 1, SeatService.tableSeatCount() do
		if SeatService.tableOccupant(i) ~= 0 then
			count += 1
		end
	end
	return count
end

-- Whether a round is being drunk right now.
local function roundOn(now: number): boolean
	return lastRound ~= nil and now - lastRound < SessionShop.ROUND_TIMES.over + 0.5
end

local function buyRound(player: Player, request: { itemId: string }): Result
	local item = SessionShop.get(request.itemId)
	local now = os.clock()
	local balance = ChipService.balance(player)
	local ok, reason, price = SessionShop.checkRound(item, balance, seatedCount(), lastRound, now)
	if not ok or not item or not price then
		if reason == "TooPoor" and price then
			return { ok = false, message = `You need {ChipRules.format(price - balance)} more chips.` }
		end
		return { ok = false, message = SessionShop.REFUSAL_TEXT[reason or "Unknown"] }
	end
	if not ChipService.spend(player, price) then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.TooPoor }
	end
	lastRound = now
	-- Started a moment ahead, so every screen slams at the same time.
	NetServer.fireAll("Shop_RoundPoured", player.DisplayName, item.id, Workspace:GetServerTimeNow() + 0.4)
	NetServer.fireAll("Shop_Announce", `{player.DisplayName} bought the table a round of {item.name}`)
	Log.info("Shop", `{player.Name} bought a round of {item.id} for {price}`)
	return { ok = true }
end

-- When each player last took a chug: os.clock().
local lastSip: { [Player]: number } = {}
local SIP_TIME = 2.4 -- the chug, then the drink goes if that was the last

-- Whether this player is drinking right now, their own drink or a round.
local function drinking(player: Player, now: number): boolean
	if now - (lastSip[player] or -math.huge) < SIP_TIME then
		return true
	end
	local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
	return roundOn(now) and spot ~= nil and spot.kind == "table"
end

-- One play of an emote; not in the middle of a drink.
local function use(player: Player, request: { itemId: string }): Result
	local item = SessionShop.get(request.itemId)
	local profile = ProfileService.get(player)
	local uses = lastUsed[player]
	if not item or not profile or not uses then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.Unknown }
	end
	local left = profile.emotePlays
	local now = os.clock()
	if drinking(player, now) then
		return { ok = false, message = "Finish your drink first." }
	end
	-- The Emote Wheel plays every emote without using up packs.
	-- One at a time across the whole wheel, so nobody fills the room with them.
	local wheel = Passes.owns(player, "emotes")
	local count = if wheel then math.huge else (left[item.id] or 0)
	local last = if wheel then uses[WHEEL_KEY] else uses[item.id]
	local ok, reason = SessionShop.checkUse(item, count, last, now, {
		hasNeed = hasNeed(player, item),
	})
	if not ok then
		return { ok = false, message = SessionShop.REFUSAL_TEXT[reason or "Unknown"] }
	end
	if not wheel then
		local remaining = (left[item.id] or 0) - 1
		if remaining > 0 then
			left[item.id] = remaining
		else
			left[item.id] = nil
		end
		publishUses(player, profile)
	end
	uses[item.id] = now
	uses[WHEEL_KEY] = now
	NetServer.fireAll("Shop_Effect", player.UserId, item.id)
	return { ok = true }
end

local function equip(player: Player, request: { category: string, itemId: string }): Result
	local attribute = SessionShop.ATTRIBUTE[request.category]
	if not attribute then
		return { ok = false, message = "That can't be worn." }
	end
	if request.itemId == "" then
		player:SetAttribute(attribute, nil)
		CosmeticsService.setWornItem(player, request.category, "")
		return { ok = true }
	end
	local item = SessionShop.get(request.itemId)
	if not item or item.category ~= request.category then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.Unknown }
	end
	if not owns(player, item) then
		return {
			ok = false,
			message = if item.pass then "That comes with a pass in the Robux shop." else "Buy it first.",
		}
	end
	local taken = takenMessage(item, player)
	if taken then
		return { ok = false, message = taken }
	end
	wear(player, item)
	return { ok = true }
end

-- Entrances: play each time the player sits down at the table (not when they stay put).
local function watchSeat(player: Player)
	local last = ""
	local function onSpot()
		local text = tostring(player:GetAttribute("HR_Spot") or "")
		local spot = Seating.decode(text)
		if spot and spot.kind == "table" and text ~= last then
			-- Give the avatar a moment to land in the seat on every screen.
			task.delay(0.6, function()
				if player.Parent and player:GetAttribute("HR_Spot") == text then
					playEntrance(player)
				end
			end)
		end
		last = text
	end
	player:GetAttributeChangedSignal("HR_Spot"):Connect(onSpot)
	onSpot()
end

function SessionShopService.init()
	ProfileService.Loaded:Connect(publishUses)
	NetServer.handle("Shop_Buy", buy)
	NetServer.handle("Shop_Equip", equip)
	NetServer.handle("Shop_Use", use)
	NetServer.handle("Shop_Round", buyRound)
	-- A chug of your drink: a short cooldown, only while holding one. The last chug
	-- finishes the drink (after its animation).
	NetServer.on("Shop_Sip", function(player: Player)
		local now = os.clock()
		local drink = drinks[player]
		if
			player:GetAttribute(SessionShop.ATTRIBUTE.drink) == nil
			or not drink
			or drink.sips <= 0
			or now - (lastSip[player] or 0) < 2.6
			or roundOn(now)
		then
			return
		end
		lastSip[player] = now
		drink.sips -= 1
		player:SetAttribute(SessionShop.SIPS_ATTRIBUTE, drink.sips)
		NetServer.fireAll("Shop_Effect", player.UserId, "sip")
		if drink.sips <= 0 then
			task.delay(SIP_TIME, function()
				if drinks[player] == drink then
					finishDrink(player)
					NetServer.fireAll("Shop_Announce", `{player.DisplayName} finished their drink`)
				end
			end)
		end
	end)
	-- A toast: free while holding a drink (Q), a short cooldown.
	local lastToast: { [Player]: number } = {}
	NetServer.on("Shop_Toast", function(player: Player)
		local now = os.clock()
		if
			player:GetAttribute(SessionShop.ATTRIBUTE.drink) == nil
			or now - (lastToast[player] or 0) < 6 -- so spamming Q does nothing
			or roundOn(now)
		then
			return
		end
		lastToast[player] = now
		NetServer.fireAll("Shop_Effect", player.UserId, "toast")
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastSip[player] = nil
		lastToast[player] = nil
		drinks[player] = nil
	end)
	local function onJoin(player: Player)
		lastUsed[player] = {}
		watchSeat(player)
		player:GetAttributeChangedSignal(SessionShop.ATTRIBUTE.seat):Connect(function()
			publishUnique()
		end)
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
end

function SessionShopService.start()
	Players.PlayerRemoving:Connect(function(player)
		lastUsed[player] = nil
		publishUnique(player) -- frees a one-per-room item
	end)
end

return SessionShopService
