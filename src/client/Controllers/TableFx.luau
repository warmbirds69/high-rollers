--!strict
-- Small effects the table games share: sparkles, a shockwave ring, pieces hopping, sounds.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)

local TableFx = {}

-- Overall level of every sound played here, on top of each sound's own volume.
TableFx.VOLUME = 0.35

function TableFx.sparkle(at: BasePart, count: number, color: Color3)
	local burst = Instance.new("ParticleEmitter")
	burst.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	burst.Rate = 0
	burst.Lifetime = NumberRange.new(0.4, 0.8)
	burst.Speed = NumberRange.new(4, 9)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Size = NumberSequence.new(0.4, 0)
	burst.Color = ColorSequence.new(color)
	burst.LightEmission = 1
	burst.Parent = at
	burst:Emit(count)
	task.delay(1.2, function()
		burst:Destroy()
	end)
end

-- A gold ring racing out across the table from `position`.
function TableFx.shockwave(parent: Instance, position: Vector3, size: number)
	local ring = Instance.new("Part")
	ring.Name = "Shockwave"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.02, 0.6, 0.6)
	ring.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	ring.Color = Theme.Color.GoldSoft
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.2
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Parent = parent
	TweenService:Create(ring, TweenInfo.new(0.45, Enum.EasingStyle.Quad), {
		Size = Vector3.new(0.02, size, size),
		Transparency = 1,
	}):Play()
	task.delay(0.5, function()
		ring:Destroy()
	end)
end

-- A piece lying on the table jumps and bounces back to where it was.
function TableFx.hop(piece: BasePart, strength: number)
	local home = piece.CFrame
	local function off(range: number): number
		return (math.random() - 0.5) * range * strength
	end
	local up = TweenService:Create(piece, TweenInfo.new(0.08, Enum.EasingStyle.Quad), {
		CFrame = (home + Vector3.new(off(0.08), (0.12 + math.random() * 0.15) * strength, off(0.08)))
			* CFrame.Angles(off(0.25), 0, off(0.25)),
	})
	up:Play()
	up.Completed:Once(function()
		TweenService:Create(
			piece,
			TweenInfo.new(0.35, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out),
			{ CFrame = home }
		):Play()
	end)
end

-- One-off sound from Roblox's built-in set.
function TableFx.sound(name: string, volume: number, speed: number)
	local sound = Instance.new("Sound")
	sound.SoundId = `rbxasset://sounds/{name}`
	sound.Volume = volume * TableFx.VOLUME
	sound.PlaybackSpeed = speed
	sound.PlayOnRemove = false
	sound.Parent = SoundService
	sound:Play()
	task.delay(4, function()
		sound:Destroy()
	end)
end

-- A handful of chips rattling: quick clicks, each at its own pitch, dying away.
function TableFx.clatter(count: number, volume: number)
	for i = 1, count do
		task.delay(((i - 1) / count) ^ 1.6 * 0.6 + math.random() * 0.02, function()
			local fade = 1 - (i - 1) / count * 0.7
			TableFx.sound("clickfast.wav", volume * fade, 1.5 + math.random() * 0.9)
		end)
	end
end

return TableFx
