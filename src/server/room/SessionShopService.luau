--!strict
-- The Table Chips shop in this room (Config/SessionShop). Every rule is checked here:
-- the price against the chip balance (ChipService), owning an item once, cooldowns,
-- one-per-room items, drink chugs.
--   * Session items are owned until the player leaves (this server's memory only).
--   * Drinks hold `sips` chugs (Shop_Sip); finished, they can be bought again. One drink
--     at a time: a new drink replaces the one in your hand.
--   * A round (Shop_Round) is one drink for everyone at the table, drunk on the spot: every
--     client plays it from Shop_RoundPoured. Chugs and toasts wait until it's over.
--   * Unique items (Royal Throne): one owner per room; the owner's name is published on
--     ReplicatedStorage.HR_Room as attribute "Taken_<itemId>".
--   * Keepsakes are saved to the profile (CosmeticsService) and worn in every server.
--   * "uses" items (emotes) are packs of plays; Shop_Use spends one and
--     plays it for everyone with Shop_Effect. Plays left: attribute HR_ShopUses.
--   * Entrances play (Shop_Effect) each time the player takes a table seat.
-- Worn items are Player attributes (SessionShop.ATTRIBUTE), drawn by every client.
-- HR_ShopOwned lists the session-owned ids (comma-separated) for the owner's panel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ProfileService = require(script.Parent.Parent.Common.ProfileService)
local CosmeticsService = require(script.Parent.Parent.Common.CosmeticsService)
local ChipService = require(script.Parent.ChipService)
local SeatService = require(script.Parent.SeatService)

local SessionShopService = {}

type Result = { ok: boolean, message: string? }

-- true = owned for the session (a drink: until it is finished).
local owned: { [Player]: { [string]: boolean | number } } = {}
local lastUsed: { [Player]: { [string]: number } } = {}
local usesLeft: { [Player]: { [string]: number } } = {}

local function publishUses(player: Player)
	player:SetAttribute(SessionShop.USES_ATTRIBUTE, SessionShop.encodeUses(usesLeft[player] or {}))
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

local function isActive(value: (boolean | number)?): boolean
	if value == true then
		return true
	end
	return type(value) == "number" and value > os.clock()
end

local function ownsSession(player: Player, id: string): boolean
	local set = owned[player]
	return set ~= nil and isActive(set[id])
end

local function publishOwned(player: Player)
	local ids = {}
	local set = owned[player]
	if set then
		for id, value in set do
			if isActive(value) then
				table.insert(ids, id)
			end
		end
	end
	table.sort(ids)
	player:SetAttribute("HR_ShopOwned", table.concat(ids, ","))
end

local function ownerOf(itemId: string): Player?
	for player, set in owned do
		if isActive(set[itemId]) then
			return player
		end
	end
	return nil
end

local function publishUnique(itemId: string)
	local folder = roomFolder()
	if folder then
		local owner = ownerOf(itemId)
		folder:SetAttribute(`Taken_{itemId}`, if owner then owner.DisplayName else nil)
	end
end

local function wear(player: Player, item: SessionShop.Item)
	local attribute = SessionShop.ATTRIBUTE[item.category]
	if attribute then
		player:SetAttribute(attribute, item.id)
		if CosmeticsService.ownsKeepsake(player, item.id) then
			CosmeticsService.setWornKeepsake(player, item.category, item.id)
		end
	end
end

local function entranceOf(player: Player): string?
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.entrance))
	if item and (ownsSession(player, item.id) or CosmeticsService.ownsKeepsake(player, item.id)) then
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

-- One drink at a time; its chugs left (also attribute HR_DrinkSips).
local drinkSips: { [Player]: number } = {}

local function finishDrink(player: Player)
	local set = owned[player]
	local id = player:GetAttribute(SessionShop.ATTRIBUTE.drink)
	if set then
		for itemId in set do
			local other = SessionShop.get(itemId)
			if other and other.kind == "sips" then
				set[itemId] = nil
			end
		end
	end
	drinkSips[player] = nil
	player:SetAttribute(SessionShop.SIPS_ATTRIBUTE, nil)
	if id ~= nil then
		player:SetAttribute(SessionShop.ATTRIBUTE.drink, nil)
	end
	publishOwned(player)
end

local function buy(player: Player, request: { itemId: string, keepsake: boolean }): Result
	local item = SessionShop.get(request.itemId)
	if request.keepsake and not ProfileService.get(player) then
		return { ok = false, message = "Your profile is still loading. Keepsakes need it to save." }
	end
	local set = owned[player]
	local uses = lastUsed[player]
	if not set or not uses then
		return { ok = false, message = "Still joining the room. Try again in a moment." }
	end
	local now = os.clock()
	local room: SessionShop.RoomState = {}
	if item then
		if item.unique then
			local owner = ownerOf(item.id)
			room.taken = owner ~= nil and owner ~= player
		end
	end
	local ok, reason, price = SessionShop.check(
		item,
		request.keepsake,
		ChipService.balance(player),
		ownsSession(player, request.itemId),
		CosmeticsService.ownsKeepsake(player, request.itemId),
		uses[request.itemId],
		now,
		room
	)
	if not ok or not item or not price then
		local message = SessionShop.REFUSAL_TEXT[reason or "Unknown"]
		if reason == "TooPoor" and price then
			message = `You need {ChipRules.format(price - ChipService.balance(player))} more chips.`
		elseif reason == "Taken" and item then
			local owner = ownerOf(item.id)
			if owner then
				message = `{owner.DisplayName} has the {item.name}. Only one per room.`
			end
		end
		return { ok = false, message = message }
	end
	if not ChipService.spend(player, price) then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.TooPoor }
	end

	if request.keepsake then
		CosmeticsService.addKeepsake(player, item.id)
	elseif item.kind == "uses" then
		local left = usesLeft[player]
		if left then
			left[item.id] = (left[item.id] or 0) + (item.uses or 1)
			publishUses(player)
		end
	elseif item.kind == "session" then
		set[item.id] = true
	elseif item.kind == "sips" then
		-- One drink at a time: the new one replaces the old one.
		finishDrink(player)
		set[item.id] = true
		drinkSips[player] = item.sips or 1
		player:SetAttribute(SessionShop.SIPS_ATTRIBUTE, drinkSips[player])
	end
	publishOwned(player)
	if item.unique then
		publishUnique(item.id)
	end

	if item.kind == "uses" then
		NetServer.fireAll("Shop_Announce", `{player.DisplayName} picked up {item.uses or 1} {item.name}`)
	else
		wear(player, item)
		local verb = if request.keepsake
			then "kept"
			elseif item.category == "seat" then "took"
			elseif item.category == "drink" then "ordered"
			else "bought"
		NetServer.fireAll("Shop_Announce", `{player.DisplayName} {verb} the {item.name}`)
		if item.category == "entrance" then
			playEntrance(player) -- a first look straight away
		end
	end
	Log.info("Shop", `{player.Name} {if request.keepsake then "kept" else "bought"} {item.id} for {price}`)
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
	local left = usesLeft[player]
	local uses = lastUsed[player]
	if not item or not left or not uses then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.Unknown }
	end
	local now = os.clock()
	if drinking(player, now) then
		return { ok = false, message = "Finish your drink first." }
	end
	local ok, reason = SessionShop.checkUse(item, left[item.id] or 0, uses[item.id], now, {
		hasNeed = hasNeed(player, item),
	})
	if not ok then
		return { ok = false, message = SessionShop.REFUSAL_TEXT[reason or "Unknown"] }
	end
	left[item.id] = (left[item.id] or 0) - 1
	uses[item.id] = now
	publishUses(player)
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
		CosmeticsService.setWornKeepsake(player, request.category, "")
		return { ok = true }
	end
	local item = SessionShop.get(request.itemId)
	if not item or item.category ~= request.category then
		return { ok = false, message = SessionShop.REFUSAL_TEXT.Unknown }
	end
	if not ownsSession(player, item.id) and not CosmeticsService.ownsKeepsake(player, item.id) then
		return { ok = false, message = "Buy it first." }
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
	NetServer.handle("Shop_Buy", buy)
	NetServer.handle("Shop_Equip", equip)
	NetServer.handle("Shop_Use", use)
	NetServer.handle("Shop_Round", buyRound)
	-- A chug of your drink: a short cooldown, only while holding one. The last chug
	-- finishes the drink (after its animation).
	NetServer.on("Shop_Sip", function(player: Player)
		local now = os.clock()
		local left = drinkSips[player]
		if
			player:GetAttribute(SessionShop.ATTRIBUTE.drink) == nil
			or not left
			or left <= 0
			or now - (lastSip[player] or 0) < 2.6
			or roundOn(now)
		then
			return
		end
		lastSip[player] = now
		left -= 1
		drinkSips[player] = left
		player:SetAttribute(SessionShop.SIPS_ATTRIBUTE, left)
		NetServer.fireAll("Shop_Effect", player.UserId, "sip")
		if left <= 0 then
			task.delay(SIP_TIME, function()
				if drinkSips[player] == 0 then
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
		drinkSips[player] = nil
	end)
	local function onJoin(player: Player)
		owned[player] = {}
		lastUsed[player] = {}
		usesLeft[player] = {}
		publishOwned(player)
		publishUses(player)
		watchSeat(player)
	end
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
end

function SessionShopService.start()
	Players.PlayerRemoving:Connect(function(player)
		local set = owned[player]
		owned[player] = nil
		lastUsed[player] = nil
		usesLeft[player] = nil
		-- Free any one-per-room item the player had.
		if set then
			for id in set do
				local item = SessionShop.get(id)
				if item and item.unique then
					publishUnique(id)
				end
			end
		end
	end)
end

return SessionShopService
