--!strict
-- Plays a named sound from Shared/Config/Sound at the shared levels. With `at` the sound
-- comes from that place in the room (quieter further away); without, it plays flat.
--   Sfx.play("chipClack", { at = part or position, volume = 1.2 })

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Sound = require(ReplicatedStorage.Shared.Config.Sound)

local Sfx = {}

local MIN_GAP = 0.035 -- the same sound twice within this is one sound
local last: { [string]: number } = {}
local folder: Folder? = nil

local function holder(): Folder
	if not folder or not folder.Parent then
		local f = Instance.new("Folder")
		f.Name = "HR_Sfx"
		f.Parent = Workspace
		folder = f
	end
	return folder :: Folder
end

export type Options = { at: (BasePart | Vector3)?, volume: number?, speed: number? }

function Sfx.play(name: string, options: Options?)
	local def = Sound.SOUNDS[name]
	if not def then
		warn(`[HR:Sfx] unknown sound {name}`)
		return
	end
	local now = os.clock()
	if now - (last[name] or 0) < (def.gap or MIN_GAP) then
		return
	end
	last[name] = now
	local o: Options = options or {}
	local s = Instance.new("Sound")
	s.SoundId = `rbxassetid://{def.ids[math.random(#def.ids)]}`
	s.Volume = def.volume * Sound.level(def.group) * (o.volume or 1)
	s.TimePosition = def.start or 0
	local range = def.speed
	s.PlaybackSpeed = (o.speed or 1)
		* (if range then range.Min + math.random() * (range.Max - range.Min) else 1)
	local at = o.at
	if at == nil then
		SoundService:PlayLocalSound(s)
		s:Destroy()
		return
	end
	-- From a place in the room.
	local anchor = Instance.new("Part")
	anchor.Name = name
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.1, 0.1, 0.1)
	anchor.Position = if typeof(at) == "Vector3" then at else (at :: BasePart).Position
	anchor.Parent = holder()
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 14
	s.RollOffMaxDistance = 90
	s.Parent = anchor
	s.Ended:Once(function()
		anchor:Destroy()
	end)
	s:Play()
	task.delay(8, function()
		if anchor.Parent then
			anchor:Destroy()
		end
	end)
end

-- Someone won the pot: a sweep of chips and two low plucked notes. Once a round at most.
function Sfx.win(at: BasePart)
	Sfx.play("chipClatter", { at = at, volume = 0.9 })
	Sfx.play("pluck", { at = at })
	task.delay(0.16, Sfx.play, "pluck", { at = at, speed = 1.335 }) -- a fourth up
end

-- Three quick rising notes: someone commented on a profile.
local NOTES = { 1, 1.26, 1.5 } -- a major chord
local jingleAt = 0

function Sfx.jingle()
	local now = os.clock()
	if now - jingleAt < 1.5 then
		return -- comments right after each other share one jingle
	end
	jingleAt = now
	for i, speed in NOTES do
		task.delay((i - 1) * 0.12, Sfx.play, "commentNote", { speed = speed })
	end
end

return Sfx
