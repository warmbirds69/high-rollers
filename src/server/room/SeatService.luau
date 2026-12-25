--!strict
-- Server-authoritative seating for a room. Players never walk: the moment a character
-- spawns it is placed in the player's spot, and moving is a request the server decides.
-- Only the host and mods can move themselves or others; people in the audience raise a
-- hand (Player attribute HR_HandAt, Shared/Room/RaisedHands) and wait to be seated.
--
-- Rules live in Shared/Room/Seating (pure, unit tested). This service applies them to
-- the map's Seat parts and keeps everyone where the server says they are:
--   * characters can't walk or jump (Humanoid locked here, controls off on the client)
--   * anyone who ends up in a seat that isn't theirs is removed and put back in their own
--   * a player who gets out of their seat is put back
--   * leaving frees the spot; respawning returns the player to the same spot
--
-- Replicated state:
--   Player attribute HR_Spot          "table:3" / "audience:12"
--   Seat attribute HR_OccupantUserId  userId, 0 when free

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local VoiceService = require(script.Parent.Parent.Common.VoiceService)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local RaisedHands = require(ReplicatedStorage.Shared.Room.RaisedHands)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local RoomMap = require(script.Parent.RoomMap)
local RoomStateService = require(script.Parent.RoomStateService)

local SeatService = {}

local RESEAT_DELAY = 0.3

local state: Seating.State
local map: RoomMap.Map
local moving: { [Player]: boolean } = {}

local function seatFor(spot: Seating.Spot): Seat
	return if spot.kind == "table" then map.tableSeats[spot.index] else map.audienceSpots[spot.index]
end

local function setOwner(spot: Seating.Spot?, userId: number)
	if not spot then
		return
	end
	local seat = seatFor(spot)
	seat:SetAttribute("HR_OccupantUserId", userId)
end

local function publish(player: Player)
	local spot = Seating.spotOf(state, player.UserId)
	player:SetAttribute("HR_Spot", Seating.encode(spot))
	-- Only the table talks: audience mics are off (they use chat).
	VoiceService.setAudienceOnly(player, spot ~= nil and spot.kind == "audience")
	if spot and spot.kind == "table" then
		player:SetAttribute(RaisedHands.ATTRIBUTE, nil) -- they got their seat
	end
end

-- The pop-up at the top: green when you're seated, red when you're not any more.
local function announceSeat(player: Player, oldSpot: Seating.Spot?, spot: Seating.Spot)
	if spot.kind == "audience" then
		NetServer.fire(
			"Moderation_Notice",
			player,
			"You've been unseated. You're in the audience.",
			"unseated"
		)
	elseif oldSpot and oldSpot.kind == "table" then
		NetServer.fire("Moderation_Notice", player, `You've been moved to seat {spot.index}.`, "seated")
	else
		NetServer.fire("Moderation_Notice", player, "You've been seated at the table.", "seated")
	end
end

local function leaveSeat(humanoid: Humanoid)
	local seatPart = humanoid.SeatPart
	if seatPart then
		local weld = seatPart:FindFirstChild("SeatWeld")
		if weld then
			weld:Destroy()
		end
	end
end

local function lockHumanoid(humanoid: Humanoid)
	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
end

-- Puts the player's character into the seat the server assigned.
-- Moving seat to seat needs care: Roblox only lets a Humanoid sit once it has fully
-- left its old seat (SeatPart cleared), which happens a moment after the weld goes.
-- So: leave, wait for SeatPart to clear, move, sit, then check and retry.
local SIT_ATTEMPTS = 4

local sitPlayer: (player: Player) -> ()
function sitPlayer(player: Player)
	local spot = Seating.spotOf(state, player.UserId)
	local character = player.Character
	if not spot or not character or not character:IsDescendantOf(workspace) then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 or not character.PrimaryPart then
		return
	end
	local seat = seatFor(spot)
	if humanoid.SeatPart == seat or moving[player] then
		return
	end

	moving[player] = true
	for _ = 1, SIT_ATTEMPTS do
		if humanoid.SeatPart and humanoid.SeatPart ~= seat then
			leaveSeat(humanoid)
			humanoid.Sit = false
			local started = os.clock()
			while humanoid.SeatPart ~= nil and os.clock() - started < 0.5 do
				task.wait()
			end
		end
		-- The assignment may have changed while we waited.
		local now = Seating.spotOf(state, player.UserId)
		if not now or not player.Parent or humanoid.Health <= 0 then
			break
		end
		seat = seatFor(now)
		local intruder = seat.Occupant
		if intruder and intruder ~= humanoid then
			leaveSeat(intruder)
		end
		character:PivotTo(seat.CFrame * CFrame.new(0, 2.5, 0))
		seat:Sit(humanoid)
		task.wait(0.2)
		if humanoid.SeatPart == seat then
			break
		end
	end
	moving[player] = nil
	local final = Seating.spotOf(state, player.UserId)
	if final and humanoid.SeatPart ~= seatFor(final) then
		if seatFor(final) ~= seat then
			-- They were given another spot while this move ran: go there now.
			task.defer(sitPlayer, player)
		else
			Log.warn("Seats", `couldn't seat {player.Name} after {SIT_ATTEMPTS} tries`)
		end
	end
end

local function move(player: Player, kind: Seating.Kind, index: number?, quick: boolean?)
	if not RoomStateService.isStaff(player) then
		NetServer.fire("Seat_Refused", player, "StaffOnly")
		return
	end
	-- Players in a table game stay put until it ends or they leave it.
	if player:GetAttribute("HR_InMatch") == true then
		NetServer.fire("Seat_Refused", player, "InMatch")
		return
	end
	local isHost = RoomStateService.isHost(player)
	if quick then
		index = Seating.quick(state, player.UserId, isHost)
		if not index then
			NetServer.fire("Seat_Refused", player, "Full")
			return
		end
	end
	local before = Seating.spotOf(state, player.UserId)
	local oldSpot = if before then { kind = before.kind, index = before.index } else nil
	local spot, reason = Seating.request(state, player.UserId, kind, index, isHost)
	if not spot then
		if reason ~= "SameSpot" then
			NetServer.fire("Seat_Refused", player, reason)
		end
		return
	end
	setOwner(oldSpot, 0)
	setOwner(spot, player.UserId)
	publish(player)
	announceSeat(player, oldSpot, spot)
	sitPlayer(player)
end

local function raiseHand(player: Player, up: boolean)
	local spot = Seating.spotOf(state, player.UserId)
	if not up then
		player:SetAttribute(RaisedHands.ATTRIBUTE, nil)
	elseif
		spot
		and spot.kind == "audience"
		and not RoomStateService.isStaff(player) -- they seat themselves
		and player:GetAttribute(RaisedHands.ATTRIBUTE) == nil -- keeps their place in line
	then
		player:SetAttribute(RaisedHands.ATTRIBUTE, workspace:GetServerTimeNow())
	end
end

local REFUSED_TEXT = {
	Full = "The audience is full right now.",
	Taken = "Someone is already in that seat.",
	HostOnly = "That seat is the host's.",
	Invalid = "That seat isn't available.",
}

-- Host and mod tool: move another player to a table seat (index, or nil for any open one) or the
-- audience.
-- The host seat stays the host's.
function SeatService.hostMove(player: Player, kind: Seating.Kind, index: number?): (boolean, string?)
	if player:GetAttribute("HR_InMatch") == true then
		return false, "They're in a table game right now."
	end
	if kind == "table" and not index then
		index = Seating.quick(state, player.UserId, false)
		if not index then
			return false, "No free seats right now."
		end
	end
	local current = Seating.spotOf(state, player.UserId)
	if current and current.kind == kind and (index == nil or current.index == index) then
		return false,
			if kind == "audience" then "They're already in the audience." else "They're already in that seat."
	end
	local oldSpot = if current then { kind = current.kind, index = current.index } else nil
	local spot, reason = Seating.request(state, player.UserId, kind, index, false)
	if not spot then
		return false, REFUSED_TEXT[reason or ""] or "Couldn't move them right now."
	end
	setOwner(oldSpot, 0)
	setOwner(spot, player.UserId)
	publish(player)
	announceSeat(player, oldSpot, spot)
	task.spawn(sitPlayer, player)
	return true, nil
end

local function watchSeat(seat: Seat)
	seat:GetPropertyChangedSignal("Occupant"):Connect(function()
		local occupant = seat.Occupant
		local ownerId = seat:GetAttribute("HR_OccupantUserId")
		if occupant then
			local intruder = Players:GetPlayerFromCharacter(occupant.Parent)
			if not intruder or intruder.UserId ~= ownerId then
				-- Someone sat where they weren't placed: remove them, return them home.
				leaveSeat(occupant)
				if intruder then
					task.defer(sitPlayer, intruder)
				end
			end
		elseif type(ownerId) == "number" and ownerId ~= 0 then
			-- The owner got out (jump, exploit, physics): put them back unless the
			-- server is moving them itself.
			local owner = Players:GetPlayerByUserId(ownerId)
			if owner and not moving[owner] then
				task.delay(RESEAT_DELAY, function()
					if owner.Parent then
						sitPlayer(owner)
					end
				end)
			end
		end
	end)
end

local function onCharacter(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	lockHumanoid(humanoid)
	if not character:WaitForChild("HumanoidRootPart", 10) then
		return
	end
	if not character:IsDescendantOf(workspace) then
		character.AncestryChanged:Wait()
	end
	sitPlayer(player)
end

local function onPlayerAdded(player: Player)
	RoomStateService.onJoin(player)
	local spot = Seating.assignOnJoin(state, player.UserId, RoomStateService.isHost(player))
	if not spot then
		player:Kick("This room is full.")
		return
	end
	setOwner(spot, player.UserId)
	publish(player)

	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

-- Table games: put a player straight into table seat `index` (taking over an AI
-- player there) or into the audience (index nil). Ignores the in-match lock, which the
-- game manages itself. Returns false if the seat isn't free.
function SeatService.place(player: Player, kind: Seating.Kind, index: number?): boolean
	local current = Seating.spotOf(state, player.UserId)
	if current and current.kind == kind and current.index == index then
		return true
	end
	local oldSpot = if current then { kind = current.kind, index = current.index } else nil
	local spot = Seating.request(state, player.UserId, kind, index, true, true)
	if not spot then
		return false
	end
	setOwner(oldSpot, 0)
	setOwner(spot, player.UserId)
	publish(player)
	task.spawn(sitPlayer, player)
	return true
end

-- Table games: the seats their AI players sit in. Nobody else is seated there.
function SeatService.holdSeats(seats: { number })
	Seating.setHeld(state, seats)
end

-- Who sits at table seat `index`, counting AI players: a real player's userId, -1 for
-- an AI player, 0 when it's free.
function SeatService.tableTaken(index: number): number
	local userId = Seating.occupant(state, "table", index)
	if userId then
		return userId
	end
	return if Seating.isHeld(state, index) then -1 else 0
end

function SeatService.hostSeat(): number
	return RoomStateService.environment().hostSeat
end

-- Who sits at table seat `index` (0 = free), and how many table seats there are.
function SeatService.tableOccupant(index: number): number
	return Seating.occupant(state, "table", index) or 0
end

function SeatService.tableSeatCount(): number
	return #map.tableSeats
end

function SeatService.init()
	local env = RoomStateService.environment()
	map = RoomMap.load(env)
	state = Seating.new(env.tableSeats, env.audienceSpots, env.hostSeat)

	-- Seats are chosen in the Players panel's seat picker, never by clicking chairs.
	local function prepare(seat: Seat)
		seat:SetAttribute("HR_OccupantUserId", 0)
		watchSeat(seat)
	end
	for _, seat in map.tableSeats do
		prepare(seat)
	end
	for _, seat in map.audienceSpots do
		prepare(seat)
	end

	NetServer.on(
		"Seat_Request",
		function(player: Player, request: { kind: Seating.Kind, index: number?, quick: boolean? })
			-- Shape, kind and index range were validated by NetServer.
			move(player, request.kind, request.index, request.quick and request.kind == "table")
		end
	)
	NetServer.on("Hand_Raise", raiseHand)
	Log.info("Room", `{env.displayName}: {env.tableSeats} table seats, {env.audienceSpots} audience spots`)
end

function SeatService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		setOwner(Seating.release(state, player.UserId), 0)
		moving[player] = nil
	end)
end

return SeatService
