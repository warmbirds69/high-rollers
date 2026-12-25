--!nonstrict
-- Chip-shop drinks, drawn by every client:
--   * HR_Drink on a player = the drink they hold (DrinkModels), full to HR_DrinkSips.
--   * Shop_Effect "sip" (click any empty part of the screen while holding one): a chug.
--     The drink goes up to the mouth, the head tips back, drops fly and the level drops.
--   * Shop_Effect "toast" (Q while holding one, free): the drink goes up high.
--   * Shop_RoundPoured (someone bought a round): a drink flies to everyone at the table, AI
--     players too, and they all thump it down together, drink it and put it down empty.
--     A drink you were already holding waits until the round is over.
--   * After a drink, no emoji: a few bubbles, and a burp with a quick nod once it's empty. Never a
--     sway, a wobble or a wavy screen: that reads as drunk, which Roblox only allows in 18+ games.
--
-- The drink follows a path worked out each frame and the right arm reaches for it with an
-- IKControl, the waist and head turning by set angles. Nothing here may read where the head or
-- hand is right now: they follow the drink, so a drink that follows them back shakes. Places are
-- worked out from the pose at rest (`headAt`) and the angles. It needs no uploaded animations (a KeyframeSequence registered on the client
-- only plays in Studio). R6 avatars get the drink but their arm stays still.
-- The server clears HR_Drink when the drink is finished.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Toast = require(script.Parent.Parent.UI.Components.Toast)
local DrinkModels = require(script.Parent.DrinkModels)
local RoomCamera = require(script.Parent.RoomCamera)
local RoomContext = require(script.Parent.RoomContext)
local SettingsController = require(script.Parent.SettingsController)
local Sfx = require(script.Parent.Sfx)

local Drinks = {}

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local CHUG_TIME, TOAST_TIME = 2.2, 1.9
local GULPS = { 0.55, 1.05, 1.55 } -- in a chug
local ROUND = SessionShop.ROUND_TIMES
local HEAD_TIP = math.rad(32) -- head right back
local LEAN, TURN = math.rad(28), math.rad(22) -- over the table, right shoulder first
local BURP_TIME, BURP_NOD = 0.6, math.rad(7) -- a burp: one small nod forward
local STRAW_TIP = 0.12 -- how far the head tips back (0..1) to sip through a straw

---------------------------------------------------------------- small helpers

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- 0 before `from`, 1 after `to`, eased between.
local function over(t: number, from: number, to: number): number
	return smooth((t - from) / (to - from))
end

local function splash(part: BasePart, at: Vector3, color: Color3, count: number, speed: number)
	local point = Instance.new("Attachment")
	point.Parent = part
	point.WorldCFrame = CFrame.new(at)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SMOKE
	e.Rate = 0
	e.Color = ColorSequence.new(color)
	e.Lifetime = NumberRange.new(0.35, 0.7)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(55, 55)
	e.Acceleration = Vector3.new(0, -18, 0)
	e.Size = NumberSequence.new(0.14, 0.28)
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Parent = point
	e:Emit(count)
	task.delay(1.2, function()
		point:Destroy()
	end)
end

local function sparkle(part: BasePart)
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = SPARKLE
	burst.Rate = 0
	burst.Lifetime = NumberRange.new(0.5, 0.9)
	burst.Speed = NumberRange.new(3, 5)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Drag = 4
	burst.Size = NumberSequence.new(0.3, 0)
	burst.Color = ColorSequence.new(Color3.fromRGB(241, 210, 122))
	burst.LightEmission = 1
	burst.Parent = part
	burst:Emit(28)
	task.delay(1.5, function()
		burst:Destroy()
	end)
end

-- A little fizz: pale bubbles drifting up off the head.
local function bubbles(head: BasePart)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARKLE
	e.Rate = 0
	e.Color = ColorSequence.new(Color3.fromRGB(255, 236, 200))
	e.Lifetime = NumberRange.new(0.6, 1.1)
	e.Speed = NumberRange.new(0.8, 1.6)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(25, 25)
	e.Size = NumberSequence.new(0.09, 0.03)
	e.Transparency = NumberSequence.new(0.2, 1)
	e.LightEmission = 0.4
	e.Parent = head
	e:Emit(7)
	task.delay(1.3, function()
		e:Destroy()
	end)
end

---------------------------------------------------------------- the arm and head

type Rig = {
	arm: IKControl,
	look: IKControl,
	lean: IKControl,
	handTarget: Attachment,
	lookTarget: Attachment,
	leanTarget: Attachment,
}

local function control(
	humanoid: Humanoid,
	name: string,
	kind: Enum.IKControlType,
	from: Instance,
	to: Instance,
	target
)
	local ik = Instance.new("IKControl")
	ik.Name = name
	ik.Type = kind
	ik.ChainRoot = from
	ik.EndEffector = to
	ik.Target = target
	ik.Weight = 0
	ik.SmoothTime = 0
	ik.Parent = humanoid
	return ik
end

local function rigFor(character: Model, root: BasePart, head: BasePart): Rig?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local arm = character:FindFirstChild("RightUpperArm")
	local hand = character:FindFirstChild("RightHand")
	local torso = character:FindFirstChild("UpperTorso")
	if not (humanoid and arm and hand and torso) then
		return nil
	end
	local handTarget = Instance.new("Attachment")
	handTarget.Name = "HR_HandTarget"
	handTarget.Parent = root
	local lookTarget = Instance.new("Attachment")
	lookTarget.Name = "HR_LookTarget"
	lookTarget.Parent = root
	local leanTarget = Instance.new("Attachment")
	leanTarget.Name = "HR_LeanTarget"
	leanTarget.Parent = root
	local rig = {
		arm = control(humanoid, "HR_DrinkArm", Enum.IKControlType.Position, arm, hand, handTarget),
		look = control(humanoid, "HR_DrinkLook", Enum.IKControlType.Rotation, head, head, lookTarget),
		lean = control(humanoid, "HR_DrinkLean", Enum.IKControlType.Rotation, torso, torso, leanTarget),
		handTarget = handTarget,
		lookTarget = lookTarget,
		leanTarget = leanTarget,
	}
	-- The waist first, then what hangs from it.
	rig.lean.Priority, rig.look.Priority, rig.arm.Priority = 1, 2, 3
	return rig
end

---------------------------------------------------------------- who has a drink

type Holder = {
	character: Model,
	player: Player?,
	root: BasePart,
	head: BasePart,
	rig: Rig?,
	own: DrinkModels.Drink?, -- from the shop
	served: DrinkModels.Drink?, -- from a round
	action: string?, -- "chug" | "toast" | "round"
	started: number, -- os.clock()
	done: { [string]: boolean }, -- things that happen once in this action
	spot: CFrame?, -- where a round's drink lands on the table
	from: Vector3?, -- and where it comes from
	reach: number, -- how far the arm is on the drink, 0..1
	headAt: Vector3, -- the head at rest, in the root's space
	tip: number, -- how far the head is tipped back, 0..1
	lean: number, -- how far they lean over the table, 0..1
	fizz: number?, -- os.clock() when the bubbles after a drink start
	burp: boolean, -- and whether there is a burp with them
}

local holders: { [Model]: Holder } = {}

local function holderFor(character: Model, player: Player?): Holder?
	local have = holders[character]
	if have then
		return have
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local head = character:FindFirstChild("Head")
	if not (root and root:IsA("BasePart") and head and head:IsA("BasePart")) then
		return nil
	end
	local holder: Holder = {
		character = character,
		player = player,
		root = root,
		head = head,
		rig = rigFor(character, root, head),
		own = nil,
		served = nil,
		action = nil,
		started = 0,
		done = {},
		spot = nil,
		from = nil,
		reach = 0,
		headAt = root.CFrame:PointToObjectSpace(head.Position),
		tip = 0,
		lean = 0,
		fizz = nil,
		burp = false,
	}
	holders[character] = holder
	return holder
end

local function release(holder: Holder)
	holders[holder.character] = nil
	for _, drink in { holder.own, holder.served } do
		drink.model:Destroy()
	end
	local rig = holder.rig
	if rig then
		rig.arm:Destroy()
		rig.look:Destroy()
		rig.lean:Destroy()
		rig.handTarget:Destroy()
		rig.lookTarget:Destroy()
		rig.leanTarget:Destroy()
	end
end

local function setShown(drink: DrinkModels.Drink, shown: boolean)
	-- Out of the world rather than see-through: particles and all.
	drink.model.Parent = if shown then Workspace else nil
end

local function begin(holder: Holder, action: string, late: number?)
	if holder.tip == 0 and holder.lean == 0 and not holder.fizz then
		holder.headAt = holder.root.CFrame:PointToObjectSpace(holder.head.Position)
	end
	holder.action = action
	holder.started = os.clock() - (late or 0)
	holder.done = { fizz = holder.done.fizz } -- the last drink's fizz may still be going
end

-- True the first time `name` is reached in this action.
local function once(holder: Holder, name: string): boolean
	if holder.done[name] then
		return false
	end
	holder.done[name] = true
	return true
end

-- Done drinking: the fizz, after `wait` seconds. A burp only once the glass is empty.
local function fizzUp(holder: Holder, burp: boolean, wait: number)
	holder.fizz = os.clock() + wait
	holder.burp = burp
	holder.done.fizz = false
end

-- The burp's nod right now, in radians, and how strongly the waist follows it. Starts the bubbles
-- and the burp on its first frame.
local function burpNod(holder: Holder): (number, number)
	local started = holder.fizz
	local t = if started then os.clock() - started else -1
	if t < 0 then
		return 0, 0
	elseif t >= BURP_TIME then
		holder.fizz = nil
		return 0, 0
	end
	if once(holder, "fizz") then
		bubbles(holder.head)
		if holder.burp then
			Sfx.play("drinkBurp", { at = holder.head })
		end
	end
	if not holder.burp then
		return 0, 0
	end
	local strength = math.sin(math.pi * t / BURP_TIME) ^ 2
	return BURP_NOD * strength, math.min(1, strength * 3)
end

---------------------------------------------------------------- where the drink goes

-- Where the drink stands (its bottom) for the hand to be at `grip`, a point in the
-- character's own space; the label faces away from them.
local function heldAt(holder: Holder, drink, grip: Vector3): CFrame
	return holder.root.CFrame * CFrame.new(grip - drink.spec.grip * drink.scale)
end

local function rest(holder: Holder, drink): CFrame
	-- In front of the chest and clear of the table.
	local low = 0.35 + 0.5 * math.max(0, drink.spec.grip.Y * drink.scale - 0.6)
	return heldAt(holder, drink, Vector3.new(1.05, low, -1.25))
end

-- At the mouth, tipped back `tilt` degrees with the head tipped `tip` (0..1): the near edge
-- of the opening touches the lips.
local function atMouth(holder: Holder, drink, tilt: number, tip: number): CFrame
	local size = holder.head.Size
	local neck = holder.headAt - Vector3.new(0, size.Y / 2, 0)
	local lips = CFrame.new(neck)
		* CFrame.Angles(tip * HEAD_TIP, 0, 0)
		* Vector3.new(0, 0.28 * size.Y, -0.56 * size.Z)
	local edge = Vector3.new(0, drink.spec.height, drink.spec.lip) * drink.scale
	return holder.root.CFrame * CFrame.new(lips) * CFrame.Angles(math.rad(tilt), 0, 0) * CFrame.new(-edge)
end

-- How far the head goes back for this drink, 0..1.
local function headBack(drink): number
	return if drink.spec.straw then STRAW_TIP else 1
end

-- Tilt while drinking: further back as it empties, with a bob for each swallow. A drink with a
-- straw only leans a little.
local function drinkingTilt(drink, p: number): number
	if drink.spec.straw then
		return 8 + 6 * p + 2 * math.sin(p * math.pi * 6)
	end
	return 48 + 52 * p + 4 * math.sin(p * math.pi * 6)
end

-- How far someone leans over the table `t` seconds into a round: in to take the drink and slam
-- it, upright to drink it, in again to put it down.
local function roundLean(t: number): number
	local first = over(t, ROUND.land * 0.4, ROUND.land) * (1 - over(t, ROUND.lift, ROUND.lift + 0.45))
	local last = over(t, ROUND.empty, ROUND.down) * (1 - over(t, ROUND.down, ROUND.down + 0.5))
	return math.max(first, last)
end

local function swallow(holder: Holder, drink, n: number)
	splash(holder.head, holder.head.Position - Vector3.new(0, 0.3, 0), drink.spec.liquid, 6, 3)
	Sfx.play("drinkGulp", { at = holder.head, speed = 0.95 + n * 0.05 })
end

-- Each pose returns the drink's place, how firmly the hand is on it (0..1) and how far the
-- head is tipped back (0..1).
local function chugPose(holder: Holder, drink, t: number): (CFrame, number, number)
	local up = over(t, 0, 0.4) * (1 - over(t, 1.8, CHUG_TIME))
	local p = math.clamp((t - 0.4) / 1.4, 0, 1)
	for n, at in GULPS do
		if t >= at and once(holder, `gulp{n}`) then
			swallow(holder, drink, n)
		end
	end
	if t >= 0.45 and holder.player and once(holder, "drain") then
		local item = SessionShop.get(drink.id)
		local left = holder.player:GetAttribute(SessionShop.SIPS_ATTRIBUTE)
		if item and type(left) == "number" then
			drink.target = math.clamp(left / (item.sips or 1), 0, 1)
			drink.rate = math.max(0.02, (drink.fill - drink.target) / 1.3)
		end
	end
	local tip = up * headBack(drink)
	return rest(holder, drink):Lerp(atMouth(holder, drink, drinkingTilt(drink, p) * up, tip), up), 1, tip
end

local function toastPose(holder: Holder, drink, t: number): (CFrame, number, number)
	local up = over(t, 0, 0.35) * (1 - over(t, 1.5, TOAST_TIME))
	if t >= 0.35 and once(holder, "sparkle") then
		sparkle(drink.root) -- no clink: it got annoying when toasts were repeated (ayds)
	end
	local high = heldAt(holder, drink, Vector3.new(1.1, 2.3, -1.1))
	return rest(holder, drink):Lerp(high, up), 1, up * 0.3
end

local function roundPose(holder: Holder, drink, t: number): (CFrame, number, number)
	local spot = holder.spot :: CFrame
	local raised = spot * CFrame.new(0, 1.35, 0.35)
	local T = ROUND
	if t < T.land then
		-- Flies in from the middle of the table, over the cards and chips.
		local p = math.clamp(t / T.land, 0, 1)
		local arc = 4 * p * (1 - p) * 1.7
		local at = (holder.from :: Vector3):Lerp(spot.Position, smooth(p)) + Vector3.new(0, arc, 0)
		return CFrame.new(at) * spot.Rotation, over(t, T.land * 0.5, T.land), 0
	elseif t < T.slam then
		-- Up, then down hard.
		local top = T.slam - 0.13
		if t < top then
			return spot:Lerp(raised, over(t, T.land + 0.1, top - 0.08)), 1, 0
		end
		local fall = (t - top) / (T.slam - top)
		return raised:Lerp(spot, fall * fall), 1, 0
	elseif t < T.lift then
		if once(holder, "slam") then
			splash(
				drink.root,
				DrinkModels.point(drink, Vector3.new(0, drink.spec.height, 0)),
				drink.spec.surface,
				16,
				7
			)
			Sfx.play("drinkClink", { at = drink.root })
		end
		-- A short rattle as it hits.
		local shake = math.exp(-(t - T.slam) * 14) * 0.07
		local rattle = CFrame.new(0, math.abs(math.sin(t * 60)) * shake, 0)
		return spot * rattle * CFrame.Angles(0, 0, math.sin(t * 70) * shake), 1, 0
	elseif t < T.empty then
		local up = over(t, T.lift, T.lift + 0.45)
		local p = math.clamp((t - T.lift - 0.4) / (T.empty - T.lift - 0.4), 0, 1)
		if p > 0 and once(holder, "drain") then
			drink.target = 0
			drink.rate = 1 / (T.empty - T.lift - 0.45)
		end
		for n = 1, 3 do
			if p >= n / 3.6 and once(holder, `gulp{n}`) then
				swallow(holder, drink, n)
			end
		end
		local tip = up * headBack(drink)
		return spot:Lerp(atMouth(holder, drink, drinkingTilt(drink, p) * up, tip), up), 1, tip
	end
	local down = over(t, T.empty, T.down)
	if t >= T.down and once(holder, "down") then
		Sfx.play("drinkClink", { at = drink.root, volume = 0.6, speed = 1.1 })
		-- Around the table one after another, not all in one go.
		fizzUp(holder, true, 0.35 + math.random() * 0.5)
	end
	local tip = (1 - down) * headBack(drink)
	local from = atMouth(holder, drink, drinkingTilt(drink, 1) * (1 - down), tip)
	return from:Lerp(spot, down), 1 - over(t, T.down, T.down + 0.35), tip
end

---------------------------------------------------------------- every frame

local function step(holder: Holder, dt: number)
	local t = os.clock() - holder.started
	local action = holder.action
	if
		(action == "chug" and t >= CHUG_TIME)
		or (action == "toast" and t >= TOAST_TIME)
		or (action == "round" and t >= ROUND.over)
	then
		if action == "round" and holder.served then
			holder.served.model:Destroy()
			holder.served = nil
			if holder.own then
				setShown(holder.own, true)
			end
		elseif action == "chug" then
			local player = holder.player
			fizzUp(holder, player ~= nil and player:GetAttribute(SessionShop.SIPS_ATTRIBUTE) == 0, 0)
		end
		holder.action = nil
		action = nil
	end
	local drink = if action == "round" then holder.served else holder.own
	local want, tip = 0, 0
	if drink then
		local place: CFrame
		if action == "round" then
			place, want, tip = roundPose(holder, drink, t)
		elseif action == "chug" then
			place, want, tip = chugPose(holder, drink, t)
		elseif action == "toast" then
			place, want, tip = toastPose(holder, drink, t)
		else
			place, want = rest(holder, drink), 1
		end
		DrinkModels.place(drink, place)
		DrinkModels.pour(drink, dt)
	end
	local rig = holder.rig
	-- The arm eases on and off the drink, so it never snaps.
	holder.reach += (want - holder.reach) * (1 - math.exp(-dt * 16))
	if rig then
		if drink then
			rig.handTarget.WorldPosition = DrinkModels.point(drink, drink.spec.grip)
		end
		rig.arm.Weight = holder.reach
		rig.arm.Enabled = holder.reach > 0.01
		local lean = if action == "round" then roundLean(t) else 0
		local nod, nodWeight = burpNod(holder)
		rig.leanTarget.CFrame = CFrame.Angles(0, lean * TURN, 0) * CFrame.Angles(-lean * LEAN - nod, 0, 0)
		rig.lean.Weight = math.max(math.min(1, lean * 4), nodWeight)
		rig.lean.Enabled = rig.lean.Weight > 0
		rig.lookTarget.CFrame = CFrame.Angles(tip * HEAD_TIP, 0, 0)
		rig.look.Weight = math.min(1, tip * 4)
		rig.look.Enabled = tip > 0
		holder.tip, holder.lean = tip, lean
	end
	if not drink and holder.reach < 0.01 and not (rig and holder.fizz) then
		release(holder)
	end
end

---------------------------------------------------------------- shop drinks

local function levelOf(player: Player, item): number
	local left = player:GetAttribute(SessionShop.SIPS_ATTRIBUTE)
	if type(left) ~= "number" then
		return 1
	end
	return math.clamp(left / (item.sips or 1), 0, 1)
end

local function apply(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local item = SessionShop.get(player:GetAttribute(SessionShop.ATTRIBUTE.drink))
	local holder = holders[character]
	if holder and holder.own then
		if item and holder.own.id == item.id then
			return
		end
		holder.own.model:Destroy()
		holder.own = nil
	end
	if not (item and DrinkModels.has(item.id)) then
		return -- `step` lets the arm down and tidies up
	end
	holder = holderFor(character, player)
	local drink = holder and DrinkModels.build(item.id)
	if not (holder and drink) then
		return
	end
	drink.target = levelOf(player, item)
	drink.fill = drink.target
	holder.own = drink
	setShown(drink, holder.action ~= "round")
end

local function track(player: Player)
	player:GetAttributeChangedSignal(SessionShop.ATTRIBUTE.drink):Connect(function()
		apply(player)
	end)
	-- A second drink of the same kind: full again.
	player:GetAttributeChangedSignal(SessionShop.SIPS_ATTRIBUTE):Connect(function()
		local holder = player.Character and holders[player.Character]
		local own = holder and holder.own
		local item = own and SessionShop.get(own.id)
		if own and item and levelOf(player, item) > own.target then
			own.target = levelOf(player, item)
		end
	end)
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 10)
		character:WaitForChild("RightHand", 3)
		apply(player)
	end)
	if player.Character then
		task.spawn(apply, player)
	end
end

---------------------------------------------------------------- a round for the table

-- Everyone at the table, AI players included: { character, player?, seat }.
local function atTheTable()
	local list = {}
	for _, player in Players:GetPlayers() do
		local spot = Seating.decode(tostring(player:GetAttribute("HR_Spot") or ""))
		if spot and spot.kind == "table" and player.Character then
			table.insert(list, { character = player.Character, player = player, seat = spot.index })
		end
	end
	local bots = Workspace:FindFirstChild("HR_TableBots")
	for _, bot in if bots then bots:GetChildren() else {} do
		local seat = bot:GetAttribute("HR_Seat")
		if bot:IsA("Model") and type(seat) == "number" then
			table.insert(list, { character = bot, player = nil, seat = seat })
		end
	end
	return list
end

-- The bare edge of the table between a seat and its cards, a little to the right; the drink
-- faces the way the player does. Also the middle of the table, where rounds come from.
local function tableSpot(seatIndex: number, wide: number): (CFrame?, Vector3?)
	local context = RoomContext.get()
	local seat = context and context.tableSeats[seatIndex]
	local map = seat and seat:FindFirstAncestorOfClass("Model")
	while map and not map:FindFirstChild("Markers") do
		map = map:FindFirstAncestorOfClass("Model")
	end
	local markers = map and map:FindFirstChild("Markers")
	local area = markers and markers:FindFirstChild(`CardArea_{seatIndex}`)
	if not (seat and area and area:IsA("BasePart")) then
		return nil, nil
	end
	local top = area.Position.Y + area.Size.Y / 2
	local cards = area.CFrame * CFrame.new(0, 0, area.Size.Z / 2) -- the near edge of the cards
	local at = cards * CFrame.new(0.55, 0, wide + 0.12)
	local middle, count = Vector3.zero, 0
	for _, other in markers:GetChildren() do
		if other:IsA("BasePart") and string.match(other.Name, "^CardArea_%d+$") then
			middle += other.Position
			count += 1
		end
	end
	return CFrame.new(at.X, top, at.Z) * area.CFrame.Rotation, middle / count + Vector3.new(0, 0.4, 0)
end

local function pourRound(buyerName: string, itemId: string, startAt: number)
	local item = SessionShop.get(itemId)
	if not (item and DrinkModels.has(itemId)) then
		return
	end
	Toast.show(`{buyerName} treated the table: {item.name}!`, "success", 4)
	local late = Workspace:GetServerTimeNow() - startAt
	if late < 0 then
		task.wait(-late)
		late = 0
	end
	if late > ROUND.slam then
		return
	end
	local served = 0
	local thudAt: BasePart? = nil
	for _, seat in atTheTable() do
		local holder = holderFor(seat.character, seat.player)
		local drink = holder and DrinkModels.build(itemId)
		local spot, from = tableSpot(seat.seat, if drink then 0.66 * drink.scale else 0)
		if holder and drink and spot and from then
			if holder.served then
				holder.served.model:Destroy()
			end
			if holder.own then
				setShown(holder.own, false)
			end
			holder.served, holder.spot, holder.from = drink, spot, from
			DrinkModels.place(drink, CFrame.new(from) * spot.Rotation)
			setShown(drink, true)
			begin(holder, "round", late)
			served += 1
			thudAt = thudAt or holder.root
		elseif drink then
			drink.model:Destroy()
		end
	end
	if served == 0 then
		return
	end
	-- The whole table hits at once: one big thud, bigger with more people.
	task.delay(ROUND.slam - late, function()
		if thudAt and thudAt.Parent then
			Sfx.play("drinkThud", { at = thudAt, volume = math.min(1.4, 0.6 + served * 0.1) })
		end
		if not SettingsController.current().reducedMotion then
			RoomCamera.kick(math.min(0.5, 0.15 + served * 0.04), 0.35)
		end
	end)
end

function Drinks.start()
	for _, player in Players:GetPlayers() do
		track(player)
	end
	Players.PlayerAdded:Connect(track)
	NetClient.on("Shop_Effect", function(userId: number, itemId: string)
		if itemId ~= "sip" and itemId ~= "toast" then
			return
		end
		local player = Players:GetPlayerByUserId(userId)
		local holder = player and player.Character and holders[player.Character]
		if holder and holder.own and not holder.action then
			begin(holder, if itemId == "sip" then "chug" else "toast")
		end
	end)
	NetClient.on("Shop_RoundPoured", pourRound)
	RunService.PreAnimation:Connect(function(dt)
		for character, holder in holders do
			if character.Parent and holder.root.Parent and holder.head.Parent then
				step(holder, dt)
			else
				release(holder)
			end
		end
	end)
end

return Drinks
