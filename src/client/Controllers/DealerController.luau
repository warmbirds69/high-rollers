--!nonstrict
-- Animates the dealer (Services/DealerService builds him) in code: every move is a set
-- of joint angles on his R15 Motor6Ds, blended smoothly. No uploaded animation assets
-- are needed, and every client plays the same moves from the dealer's seed and the
-- shared server clock, so all players see him do the same thing at the same time.
--
-- Layers, from low to high:
--   rest pose      hands resting forward over the table edge, plus slow breathing
--   idle moves     small random moves every few seconds (look around, look at a player,
--                  tap fingers, adjust sleeves, cross arms, lean on the table, shift
--                  weight, scratch head, look at the cards, a bored sigh), each with a
--                  little random speed and size, always blending in and out of rest
--   actions        gameplay moves (push the prize, shuffle, deal, round end) queued by
--                  DealerController.perform; while one runs no idle starts, and each
--                  finishes before the next begins (later stages fill these in)
--
-- Cheap when idle: off screen or far away he updates 5 times a second, not every frame.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DealerController = {}

local JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightHip",
	"RightKnee",
	"LeftHip",
	"LeftKnee",
}

-- A pose: joint -> Vector3 of degrees (x = pitch, y = yaw, z = roll), added to rest.
-- Signs for R15: +x on a shoulder/elbow swings the arm forward and up; +z on the right
-- shoulder moves it out to the side (-z on the left); +y on the neck turns the head to
-- his left; -x on the neck looks down; -x on the waist leans forward.
type Pose = { [string]: Vector3 }

local REST: Pose = {
	RightShoulder = Vector3.new(24, 0, 4),
	RightElbow = Vector3.new(34, 0, 0),
	LeftShoulder = Vector3.new(24, 0, -4),
	LeftElbow = Vector3.new(34, 0, 0),
	Neck = Vector3.new(-6, 0, 0),
}

local function v(x: number, y: number?, z: number?): Vector3
	return Vector3.new(x, y or 0, z or 0)
end

-- An idle: keys (time 0..1 -> pose offset); in between they blend with smoothstep.
-- The first and last keys are rest (empty), so every idle blends in and out. `wiggle`
-- adds small fast motion on top (finger taps, scratching) while the idle is held.
type Idle = {
	name: string,
	duration: number,
	keys: { { t: number, pose: Pose } },
	wiggle: ((t: number, w: number) -> Pose)?,
	lookAt: boolean?, -- turns the head to a seated player
}

local IDLES: { Idle } = {
	{
		name = "lookAround",
		duration = 3.4,
		keys = {
			{ t = 0, pose = {} },
			{ t = 0.25, pose = { Neck = v(0, 34, 0), Waist = v(0, 8, 0) } },
			{ t = 0.4, pose = { Neck = v(0, 34, 0), Waist = v(0, 8, 0) } },
			{ t = 0.68, pose = { Neck = v(2, -30, 0), Waist = v(0, -7, 0) } },
			{ t = 0.8, pose = { Neck = v(2, -30, 0), Waist = v(0, -7, 0) } },
			{ t = 1, pose = {} },
		},
	},
	{
		name = "lookAtPlayer",
		duration = 3,
		lookAt = true,
		keys = { { t = 0, pose = {} }, { t = 0.2, pose = {} }, { t = 0.8, pose = {} }, { t = 1, pose = {} } },
	},
	{
		name = "scratchHead",
		duration = 2.6,
		keys = {
			{ t = 0, pose = {} },
			{
				t = 0.28,
				pose = {
					RightShoulder = v(128, 0, 26),
					RightElbow = v(92, 0, 0),
					Neck = v(-6, -8, -8),
				},
			},
			{
				t = 0.72,
				pose = {
					RightShoulder = v(128, 0, 26),
					RightElbow = v(92, 0, 0),
					Neck = v(-6, -8, -8),
				},
			},
			{ t = 1, pose = {} },
		},
		wiggle = function(t, w)
			return { RightElbow = v(math.sin(t * 55) * 7 * w), RightWrist = v(math.sin(t * 55 + 1) * 10 * w) }
		end,
	},
	{
		name = "adjustSleeves",
		duration = 2.4,
		keys = {
			{ t = 0, pose = {} },
			{
				t = 0.3,
				pose = {
					LeftShoulder = v(34, 0, 32),
					LeftElbow = v(62, 0, 0),
					RightShoulder = v(14, 0, -18),
					RightElbow = v(48, 0, 0),
					Neck = v(-16, 10, 0),
				},
			},
			{
				t = 0.7,
				pose = {
					LeftShoulder = v(34, 0, 32),
					LeftElbow = v(62, 0, 0),
					RightShoulder = v(14, 0, -18),
					RightElbow = v(48, 0, 0),
					Neck = v(-16, 10, 0),
				},
			},
			{ t = 1, pose = {} },
		},
		wiggle = function(t, w)
			return { LeftWrist = v(0, 0, math.sin(t * 22) * 9 * w), LeftElbow = v(math.sin(t * 22) * 4 * w) }
		end,
	},
	{
		name = "tapFingers",
		duration = 3.2,
		keys = {
			{ t = 0, pose = {} },
			{ t = 0.18, pose = { RightShoulder = v(10), RightElbow = v(-6), Neck = v(-8, -10, 0) } },
			{ t = 0.85, pose = { RightShoulder = v(10), RightElbow = v(-6), Neck = v(-8, -10, 0) } },
			{ t = 1, pose = {} },
		},
		wiggle = function(t, w)
			local tap = math.max(0, math.sin(t * 40))
			return { RightWrist = v(-tap * 14 * w) }
		end,
	},
	{
		name = "lookAtCards",
		duration = 2.6,
		keys = {
			{ t = 0, pose = {} },
			{ t = 0.3, pose = { Neck = v(-24, 0, 0), Waist = v(-6) } },
			{ t = 0.75, pose = { Neck = v(-24, 6, 0), Waist = v(-6) } },
			{ t = 1, pose = {} },
		},
	},
	{
		name = "crossArms",
		duration = 4.4,
		keys = {
			{ t = 0, pose = {} },
			{
				t = 0.2,
				pose = {
					RightShoulder = v(36, 0, -42),
					RightElbow = v(70, 0, 0),
					LeftShoulder = v(30, 0, 44),
					LeftElbow = v(70, 0, 0),
					Waist = v(4),
					Neck = v(8),
				},
			},
			{
				t = 0.82,
				pose = {
					RightShoulder = v(36, 0, -42),
					RightElbow = v(70, 0, 0),
					LeftShoulder = v(30, 0, 44),
					LeftElbow = v(70, 0, 0),
					Waist = v(4),
					Neck = v(8, -6, 0),
				},
			},
			{ t = 1, pose = {} },
		},
	},
	{
		name = "leanOnTable",
		duration = 4,
		keys = {
			{ t = 0, pose = {} },
			{
				t = 0.25,
				pose = {
					Waist = v(-14),
					RightShoulder = v(20),
					LeftShoulder = v(20),
					RightElbow = v(-22),
					LeftElbow = v(-22),
					Neck = v(12),
				},
			},
			{
				t = 0.78,
				pose = {
					Waist = v(-14, 4, 0),
					RightShoulder = v(20),
					LeftShoulder = v(20),
					RightElbow = v(-22),
					LeftElbow = v(-22),
					Neck = v(12, -6, 0),
				},
			},
			{ t = 1, pose = {} },
		},
	},
	{
		name = "shiftWeight",
		duration = 3.6,
		keys = {
			{ t = 0, pose = {} },
			{
				t = 0.35,
				pose = { Root = v(0, 0, 4), Waist = v(0, 0, -3), LeftKnee = v(-12), LeftHip = v(6, 0, -4) },
			},
			{
				t = 0.7,
				pose = { Root = v(0, 0, 4), Waist = v(0, 0, -3), LeftKnee = v(-12), LeftHip = v(6, 0, -4) },
			},
			{ t = 1, pose = {} },
		},
	},
	{
		name = "bored",
		duration = 3.2,
		keys = {
			{ t = 0, pose = {} },
			{
				t = 0.3,
				pose = {
					Neck = v(-8, 0, 14),
					Waist = v(-4),
					RightShoulder = v(-6, 0, -3),
					LeftShoulder = v(-6, 0, 3),
				},
			},
			{ t = 0.5, pose = { Neck = v(4, 0, 12), Waist = v(3) } }, -- the sigh
			{
				t = 0.75,
				pose = {
					Neck = v(-8, 0, 14),
					Waist = v(-4),
					RightShoulder = v(-6, 0, -3),
					LeftShoulder = v(-6, 0, 3),
				},
			},
			{ t = 1, pose = {} },
		},
	},
}

local dealer: Model? = nil
local motors: { [string]: Motor6D } = {}
local root: BasePart? = nil
local head: BasePart? = nil

-- The shared idle schedule: the same seeded generator on every client, stepped along
-- the server clock from the dealer's epoch.
local schedule = nil -- { rng, current = { idle, start, speed, amp, target } }

local function newSlot(rng: Random, after: number)
	local idle = IDLES[rng:NextInteger(1, #IDLES)]
	local speed = 0.85 + rng:NextNumber() * 0.35
	return {
		idle = idle,
		start = after + 4 + rng:NextNumber() * 5, -- 4-9 s of plain rest first
		duration = idle.duration / speed,
		amp = 0.8 + rng:NextNumber() * 0.3,
		pick = rng:NextInteger(1, 1000), -- which seated player to look at
	}
end

local function currentSlot(now: number)
	if not schedule then
		return nil
	end
	local slot = schedule.slot
	while now > slot.start + slot.duration do
		slot = newSlot(schedule.rng, slot.start + slot.duration)
	end
	schedule.slot = slot
	return if now >= slot.start then slot else nil
end

local function add(into: Pose, extra: Pose, scale: number)
	for name, d in extra do
		into[name] = (into[name] or Vector3.zero) + d * scale
	end
end

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

local function sample(idle: Idle, t: number): Pose
	local keys = idle.keys
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b.t then
			local f = smooth((t - a.t) / math.max(b.t - a.t, 1e-3))
			local out: Pose = {}
			for _, name in JOINTS do
				local pa = a.pose[name] or Vector3.zero
				local pb = b.pose[name] or Vector3.zero
				if pa ~= Vector3.zero or pb ~= Vector3.zero then
					out[name] = pa:Lerp(pb, f)
				end
			end
			return out
		end
	end
	return {}
end

-- The seated player to look at (the same pick on every client).
local function lookTarget(pick: number): Vector3?
	local list = {}
	for _, player in Players:GetPlayers() do
		local spot = player:GetAttribute("HR_Spot")
		local character = player.Character
		local h = character and character:FindFirstChild("Head")
		if type(spot) == "string" and string.sub(spot, 1, 6) == "table:" and h then
			table.insert(list, { id = player.UserId, at = h.Position })
		end
	end
	if #list == 0 then
		return nil
	end
	table.sort(list, function(a, b)
		return a.id < b.id
	end)
	return list[(pick % #list) + 1].at
end

-- Gameplay actions (filled in by later stages): name -> function(t, data) -> Pose?,
-- returning nil when finished.
local ACTIONS: { [string]: (t: number, data: any) -> Pose? } = {}
local queue = {} -- { { name, start, data } }

-- Queues a gameplay action at server time `start` (default now). Actions run in order;
-- idle moves wait until the queue is empty.
function DealerController.perform(name: string, start: number?, data: any?)
	if not ACTIONS[name] then
		return
	end
	table.insert(queue, { name = name, start = start or Workspace:GetServerTimeNow(), data = data })
end

function DealerController.register(name: string, action: (t: number, data: any) -> Pose?)
	ACTIONS[name] = action
end

function DealerController.model(): Model?
	return dealer
end

function DealerController.root(): BasePart?
	return root
end

-- His hand part ("Right" or "Left"), for props that follow it.
function DealerController.hand(side: string): BasePart?
	local d = dealer
	local h = d and d:FindFirstChild(`{side}Hand`)
	return if h and h:IsA("BasePart") then h else nil
end

-- While a match runs he watches whoever's turn it is (the table sets this).
local focus: (() -> Vector3?)? = nil
function DealerController.setFocus(fn: (() -> Vector3?)?)
	focus = fn
end

---------------------------------------------------------------- gameplay moves

local function blend(a: Pose, b: Pose, f: number): Pose
	local out: Pose = {}
	f = smooth(f)
	for _, name in JOINTS do
		local pa = a[name] or Vector3.zero
		local pb = b[name] or Vector3.zero
		if pa ~= Vector3.zero or pb ~= Vector3.zero then
			out[name] = pa:Lerp(pb, f)
		end
	end
	return out
end

-- Plays a list of { until, pose } keys from rest; nil once past the last key.
local function track(keys: { { number | Pose } }, t: number): Pose?
	local fromT, fromPose = 0, {}
	for _, key in keys do
		local untilT, pose = key[1] :: number, key[2] :: Pose
		if t <= untilT then
			return blend(fromPose, pose, (t - fromT) / math.max(untilT - fromT, 1e-3))
		end
		fromT, fromPose = untilT, pose
	end
	return nil
end

local REACH: Pose = {
	RightShoulder = v(40, 0, -8),
	RightElbow = v(10),
	LeftShoulder = v(40, 0, 8),
	LeftElbow = v(10),
	Waist = v(-12),
	Neck = v(-14),
}
local TOGETHER: Pose = {
	RightShoulder = v(48, 0, -6),
	RightElbow = v(36),
	LeftShoulder = v(48, 0, 6),
	LeftElbow = v(36),
	Waist = v(-6),
	Neck = v(-18),
}
local APART: Pose = {
	RightShoulder = v(48, 0, 14),
	RightElbow = v(30),
	LeftShoulder = v(48, 0, -14),
	LeftElbow = v(30),
	Waist = v(-6),
	Neck = v(-16),
}
local SQUARE: Pose = {
	RightShoulder = v(36, 0, -8),
	RightElbow = v(18),
	LeftShoulder = v(36, 0, 8),
	LeftElbow = v(18),
	Waist = v(-10),
	Neck = v(-16),
}

-- The shuffle (CalledBluff.SHUFFLE_TIME long): reach for the deck, lift it, three
-- riffles (hands apart, then together), square it on the table, back to rest.
-- DealerController.SHUFFLE_KEYS tells the table when each part happens.
DealerController.SHUFFLE_KEYS = {
	lift = 0.55, -- deck leaves the table
	riffles = { 0.55, 1.03, 1.51 }, -- each: 0.2 s apart, 0.28 s together
	down = 2.25, -- deck back on the table
	done = 2.6,
}
local SHUFFLE: { { number | Pose } } = {
	{ 0.35, REACH },
	{ 0.55, TOGETHER },
	{ 0.75, APART },
	{ 1.03, TOGETHER },
	{ 1.23, APART },
	{ 1.51, TOGETHER },
	{ 1.71, APART },
	{ 1.99, TOGETHER },
	{ 2.25, SQUARE },
	{ 2.6, {} },
}
DealerController.register("shuffle", function(t)
	return track(SHUFFLE, t)
end)

-- Pushing the House Prize in (CalledBluff.PUSH_TIME): reach both hands to the pile,
-- lean in with his shoulders and body and drive it forward, let it go (it glides on to
-- the middle), watch it land, back to rest. PUSH_KEYS tells the table when.
DealerController.PUSH_KEYS = { contact = 0.35, release = 0.85, landed = 2.0, done = 2.2 }
local PUSH_REACH: Pose = {
	RightShoulder = v(44, 0, -10),
	RightElbow = v(6),
	LeftShoulder = v(44, 0, 10),
	LeftElbow = v(6),
	Waist = v(-16),
	Neck = v(-10),
}
local PUSH_DRIVE: Pose = {
	RightShoulder = v(62, 0, -12),
	RightElbow = v(-26),
	LeftShoulder = v(62, 0, 12),
	LeftElbow = v(-26),
	Waist = v(-28),
	Neck = v(6),
	RightHip = v(14),
	LeftHip = v(14),
}
local PUSH_WATCH: Pose = { Waist = v(-8), Neck = v(-4), RightShoulder = v(10), LeftShoulder = v(10) }
local PUSH: { { number | Pose } } = {
	{ 0.35, PUSH_REACH },
	{ 0.85, PUSH_DRIVE },
	{ 1.15, PUSH_WATCH },
	{ 2.0, PUSH_WATCH },
	{ 2.2, {} },
}
DealerController.register("push", function(t)
	return track(PUSH, t)
end)

-- Points at a player (the one who lost the call). data = { yaw }.
DealerController.register("point", function(t, data)
	local yaw = data.yaw or 0
	local arm = if yaw < 0 then "Right" else "Left"
	local side = if arm == "Right" then 1 else -1
	local pose: Pose = {
		[`{arm}Shoulder`] = v(70, 0, side * math.clamp(math.abs(yaw) * 0.6, 0, 50)),
		[`{arm}Elbow`] = v(-20),
		Waist = v(0, yaw * 0.4, 0),
		Neck = v(4, yaw * 0.45, 0),
	}
	return track({ { 0.3, pose }, { 1.1, pose }, { 1.5, {} } }, t)
end)

-- Applauds the winner. data = { yaw }.
DealerController.register("clap", function(t, data)
	if t > 2.4 then
		return nil
	end
	local yaw = data.yaw or 0
	local env = smooth(t / 0.3) * smooth((2.4 - t) / 0.4)
	local beat = math.abs(math.sin(t * 9))
	local out: Pose = {}
	add(out, {
		RightShoulder = v(58, 0, -18 + beat * 12),
		RightElbow = v(50),
		LeftShoulder = v(58, 0, 18 - beat * 12),
		LeftElbow = v(50),
		Waist = v(2, yaw * 0.35, 0),
		Neck = v(8, yaw * 0.45, 0),
	}, env)
	return out
end)

-- Dealing: the left hand holds the deck; for each card the right hand goes to the deck,
-- swings towards the player and lets go (at DEAL_RELEASE of the step), then comes back.
-- data = { step, yaws = { degrees to each card's player, + = his left } }.
local HOLD: Pose = { LeftShoulder = v(30, 0, 6), LeftElbow = v(32), Neck = v(-8) }
DealerController.register("deal", function(t, data)
	local step = data.step
	local n = #data.yaws
	if t > n * step + 0.35 then
		return nil
	end
	local i = math.clamp(math.floor(t / step) + 1, 1, n)
	local p = (t - (i - 1) * step) / step
	local yaw = data.yaws[i]
	local take: Pose = { RightShoulder = v(32, 0, -14), RightElbow = v(26), Waist = v(-6) }
	local throw: Pose = {
		RightShoulder = v(44, 0, math.clamp(-yaw * 0.5, -10, 35)),
		RightElbow = v(-12),
		Waist = v(-4, yaw * 0.45, 0),
		Neck = v(-4, yaw * 0.35, 0),
	}
	local hand: Pose
	if p < 0.4 then
		hand = take
	elseif p < 0.7 then
		hand = blend(take, throw, (p - 0.4) / 0.3)
	else
		hand = blend(throw, take, (p - 0.7) / 0.3)
	end
	-- In and out of the deal smoothly.
	local env = smooth(t / 0.25) * smooth((n * step + 0.35 - t) / 0.3)
	local out: Pose = {}
	add(out, HOLD, env)
	add(out, hand, env)
	return out
end)

local function apply(pose: Pose)
	for _, name in JOINTS do
		local motor = motors[name]
		if motor then
			local d = (REST[name] or Vector3.zero) + (pose[name] or Vector3.zero)
			motor.Transform = CFrame.Angles(math.rad(d.X), math.rad(d.Y), math.rad(d.Z))
		end
	end
end

local shown: Pose = {} -- what's on screen, eased towards each frame's pose
local lookYaw, lookPitch = 0, 0
local SMALL_IDLES = { tapFingers = true, shiftWeight = true, adjustSleeves = true }

-- Eases the shown pose towards `pose` (so switching moves never snaps), then applies it.
local function ease(pose: Pose, dt: number)
	local k = 1 - math.exp(-dt * 20)
	for _, name in JOINTS do
		local target = pose[name] or Vector3.zero
		local current = shown[name] or Vector3.zero
		shown[name] = current:Lerp(target, k)
	end
	apply(shown)
end

local function frame(now: number, dt: number)
	local pose: Pose = {}
	-- Breathing, always.
	local breath = math.sin(now * 1.7)
	add(pose, {
		Waist = v(breath * 1.2),
		Neck = v(-breath * 0.8),
		RightShoulder = v(0, 0, breath * 0.8),
		LeftShoulder = v(0, 0, -breath * 0.8),
	}, 1)
	-- A gameplay action takes over.
	local job = queue[1]
	if job and now >= job.start then
		local out = ACTIONS[job.name](now - job.start, job.data)
		if out then
			add(pose, out, 1)
			ease(pose, dt)
			return
		end
		table.remove(queue, 1)
	end
	-- In a match: he watches whoever's turn it is (small idle moves still play).
	local target = focus and focus()
	if target and root then
		local d = (root :: BasePart).CFrame:PointToObjectSpace(target)
		local yaw = math.clamp(math.deg(math.atan2(-d.X, -d.Z)), -70, 70)
		local pitch = math.clamp(math.deg(math.atan2(d.Y - 1.5, math.sqrt(d.X * d.X + d.Z * d.Z))), -30, 15)
		local k = 1 - math.exp(-dt * 5)
		lookYaw += (yaw - lookYaw) * k
		lookPitch += (pitch - lookPitch) * k
		add(pose, { Neck = v(lookPitch * 0.8, lookYaw * 0.65, 0), Waist = v(0, lookYaw * 0.3, 0) }, 1)
	else
		lookYaw *= 0.9
		lookPitch *= 0.9
	end
	if #queue == 0 then
		local slot = currentSlot(now)
		if slot and target and not SMALL_IDLES[slot.idle.name] then
			slot = nil
		end
		if slot then
			local t = (now - slot.start) / slot.duration
			add(pose, sample(slot.idle, t), slot.amp)
			local hold = smooth(t / 0.2) * smooth((1 - t) / 0.2)
			if slot.idle.wiggle then
				add(pose, slot.idle.wiggle(now - slot.start, hold), 1)
			end
			if slot.idle.lookAt and root then
				local target = lookTarget(slot.pick)
				if target then
					local d = (root :: BasePart).CFrame:PointToObjectSpace(target)
					local yaw = math.clamp(math.deg(math.atan2(-d.X, -d.Z)), -65, 65)
					local pitch =
						math.clamp(math.deg(math.atan2(d.Y - 1.5, math.sqrt(d.X * d.X + d.Z * d.Z))), -25, 15)
					add(pose, { Neck = v(pitch * 0.8, yaw * 0.7, 0), Waist = v(0, yaw * 0.3, 0) }, hold)
				end
			end
		end
	end
	ease(pose, dt)
end

-- A warm spotlight from above and a violet rim light behind him, so he reads as the
-- person running the table.
local function lights(model: Model)
	local h = model:FindFirstChild("Head")
	local r = model:FindFirstChild("HumanoidRootPart")
	if not (h and r and h:IsA("BasePart") and r:IsA("BasePart")) then
		return
	end
	local rig = Instance.new("Folder")
	rig.Name = "HR_DealerLights"
	local key = Instance.new("Part")
	key.Anchored, key.CanCollide, key.CanQuery, key.CanTouch = true, false, false, false
	key.Transparency = 1
	key.Size = Vector3.new(0.2, 0.2, 0.2)
	key.CFrame = CFrame.lookAt(
		h.Position + Vector3.new(0, 7, 0) + r.CFrame.LookVector * 2.4,
		h.Position - Vector3.new(0, 1, 0)
	)
	local spot = Instance.new("SpotLight")
	spot.Face = Enum.NormalId.Front
	spot.Angle = 45
	spot.Range = 16
	spot.Brightness = 2.4
	spot.Color = Color3.fromRGB(255, 226, 180)
	spot.Shadows = true
	spot.Parent = key
	key.Parent = rig
	local rim = key:Clone()
	rim:ClearAllChildren()
	rim.CFrame = CFrame.new(h.Position + Vector3.new(0, 1.2, 0) - r.CFrame.LookVector * 2.2)
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(150, 90, 255)
	glow.Range = 9
	glow.Brightness = 1.4
	glow.Parent = rim
	rim.Parent = rig
	rig.Parent = Workspace
	model.Destroying:Connect(function()
		rig:Destroy()
	end)
end

local function attach(model: Model)
	dealer = model
	motors = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and table.find(JOINTS, d.Name) then
			motors[d.Name] = d
		end
	end
	-- This client drives the joints; the Animator would reset them every frame.
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		animator:Destroy()
	end
	root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	head = model:FindFirstChild("Head") :: BasePart?
	local seed = model:GetAttribute("HR_DealerSeed") or 1
	local epoch = model:GetAttribute("HR_DealerEpoch") or 0
	local rng = Random.new(seed)
	schedule = { rng = rng, slot = newSlot(rng, epoch) }
	lights(model)
end

-- The AI players' characters (server TableBots) sit in their chairs.
local SEATED: Pose = {
	RightHip = v(90, 0, 4),
	LeftHip = v(90, 0, -4),
	RightKnee = v(-90),
	LeftKnee = v(-90),
	RightShoulder = v(26, 0, 4),
	LeftShoulder = v(26, 0, -4),
	RightElbow = v(40),
	LeftElbow = v(40),
}
local seated: { [Model]: { [string]: Motor6D } } = {}

local function seat(model: Model)
	local joints = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			joints[d.Name] = d
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if animator then
		animator:Destroy()
	end
	seated[model] = joints
	model.Destroying:Connect(function()
		seated[model] = nil
	end)
end

local function poseSeated(now: number)
	for model, joints in seated do
		local phase = (model:GetAttribute("HR_Seat") or 1) * 1.3
		local breath = math.sin(now * 1.6 + phase)
		for name, d in SEATED do
			local m = joints[name]
			if m then
				m.Transform = CFrame.Angles(math.rad(d.X), math.rad(d.Y), math.rad(d.Z))
			end
		end
		local waist = joints.Waist
		if waist then
			waist.Transform = CFrame.Angles(math.rad(breath * 1.2 - 4), 0, 0)
		end
		local neck = joints.Neck
		if neck then
			neck.Transform =
				CFrame.Angles(math.rad(-breath * 0.8 - 6), math.rad(math.sin(now * 0.4 + phase) * 12), 0)
		end
	end
end

function DealerController.start()
	local function watchBots(folder: Instance)
		local function add(child: Instance)
			if child:IsA("Model") then
				task.delay(0.3, function()
					if child.Parent then
						seat(child)
					end
				end)
			end
		end
		for _, child in folder:GetChildren() do
			add(child)
		end
		folder.ChildAdded:Connect(add)
	end
	local bots = Workspace:FindFirstChild("HR_TableBots")
	if bots then
		watchBots(bots)
	end
	Workspace.ChildAdded:Connect(function(child)
		if child.Name == "HR_TableBots" then
			watchBots(child)
		end
	end)
	local botClock = 0
	RunService.Heartbeat:Connect(function(dt)
		botClock += dt
		if botClock >= 1 / 15 and next(seated) then
			botClock = 0
			poseSeated(Workspace:GetServerTimeNow())
		end
	end)

	local function check(child: Instance)
		if child.Name == "Dealer" and child:IsA("Model") then
			-- Give the joints a moment to replicate.
			task.delay(0.5, function()
				if child.Parent then
					attach(child)
				end
			end)
		end
	end
	for _, child in Workspace:GetChildren() do
		check(child)
	end
	Workspace.ChildAdded:Connect(check)
	local lastSlow = 0
	local lastFrame = Workspace:GetServerTimeNow()
	RunService.RenderStepped:Connect(function()
		if not (dealer and dealer.Parent and head) then
			return
		end
		local now = Workspace:GetServerTimeNow()
		local camera = Workspace.CurrentCamera
		local _, onScreen = camera:WorldToViewportPoint((head :: BasePart).Position)
		local far = (camera.CFrame.Position - (head :: BasePart).Position).Magnitude > 120
		if (not onScreen or far) and #queue == 0 and now - lastSlow < 0.2 then
			return
		end
		lastSlow = now
		frame(now, math.clamp(now - lastFrame, 0, 0.25))
		lastFrame = now
	end)
end

return DealerController
