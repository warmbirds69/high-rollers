--!nonstrict
-- The opening of a Golden Game, before its first round: the room goes dark, gold chips pour
-- onto the middle of the table while the House Prize counts up, and the last one lands with a
-- burst. Then the dealer takes the chips in and the game begins. Everyone sees the same; what
-- it is about has been decided before it starts (Streak_Golden).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Streak = require(ReplicatedStorage.Shared.Games.Streak)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Chunky = require(script.Parent.Parent.UI.Core.Chunky)
local Create = require(script.Parent.Parent.UI.Core.Create)
local Layers = require(script.Parent.Parent.UI.Core.Layers)
local ScreenState = require(script.Parent.Parent.UI.Core.ScreenState)
local Dealer = require(script.Parent.DealerController)
local RoomCamera = require(script.Parent.RoomCamera)
local Sfx = require(script.Parent.Sfx)
local TableFx = require(script.Parent.TableFx)
local TableKit = require(script.Parent.TableKit)

local GoldenGame = {}

local CHIPS = 48
local TOWERS = 7 -- one in the middle, the others round it
local TOWER_GAP = 1.02
local FALL = 0.32 -- seconds a chip falls
local FROM = 7 -- studs above where it lands
local OVERLAP = 0.3 -- it closes a little after the game has opened, so the camera carries on
local RING = 7.5 -- studs a ring of light grows to
local TOP, BOTTOM = 0.42, 0.92 -- the part of the screen for the chips, under the words

local kit = TableKit.new("HR_GoldenGame", function()
	return TOP, BOTTOM
end)
local CHIP_H, UPRIGHT = TableKit.CHIP_H, TableKit.UPRIGHT

local mood: ColorCorrectionEffect? = nil

local function slot(i: number): CFrame
	local tower, level = (i - 1) % TOWERS, (i - 1) // TOWERS
	local angle = tower * math.pi / 3
	local out = if tower == 0 then 0 else TOWER_GAP
	return kit.spot(math.cos(angle) * out, 0, math.sin(angle) * out)
		* CFrame.new(0, CHIP_H / 2 + level * CHIP_H + 0.02, 0)
		* UPRIGHT
end

local function setMood(dark: boolean)
	if dark and not mood then
		local effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "HR_GoldenMood"
		effect.Parent = Lighting
		mood = effect
	end
	local effect = mood
	if effect then
		TweenService:Create(effect, TweenInfo.new(if dark then 0.8 else 0.5), {
			Brightness = if dark then -0.14 else 0,
			Contrast = if dark then 0.25 else 0,
			TintColor = if dark then Color3.fromRGB(255, 226, 170) else Color3.new(1, 1, 1),
		}):Play()
		if not dark then
			mood = nil
			task.delay(0.6, effect.Destroy, effect)
		end
	end
end

---------------------------------------------------------------- the words

local function label(name: string, size: number, order: number): TextLabel
	local text = Create("TextLabel", {
		Name = name,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, size),
		Text = "",
		TextSize = size,
		FontFace = Theme.Font.Title,
		TextColor3 = Theme.Color.GoldSoft,
	})
	Chunky.ink(text, 3)
	return text
end

local function newWords()
	local title, number, note = label("Title", 26, 1), label("Number", 72, 2), label("Note", 20, 3)
	local holder = Create("Frame", {
		Name = "GoldenGame",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, ScreenState.belowRoomBar() * Layers.Scale:get()),
		Size = UDim2.fromOffset(560, 130),
		ZIndex = 60,
		Children = {
			Create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }),
			title,
			number,
			note,
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(holder)
	return { holder = holder, title = title, number = number, note = note }
end

local function slam(text: TextLabel, from: number)
	local size = text.TextSize
	text.TextSize = from
	TweenService:Create(text, TweenInfo.new(0.25, Enum.EasingStyle.Back), { TextSize = size }):Play()
end

---------------------------------------------------------------- the show

-- The pile flashes gold and keeps a gold glow.
local function gild(pile: Model)
	local light = Instance.new("Highlight")
	light.FillColor = Theme.Color.GoldBright
	light.FillTransparency = 0
	light.OutlineColor = Theme.Color.GoldSoft
	light.DepthMode = Enum.HighlightDepthMode.Occluded
	light.Parent = pile
	TweenService:Create(light, TweenInfo.new(0.9), { FillTransparency = 0.6 }):Play()
end

-- Gold glitter coming down over the whole table.
local function glitter()
	local cloud = Instance.new("Part")
	cloud.Name = "Glitter"
	cloud.Anchored, cloud.CanCollide, cloud.CanQuery, cloud.CanTouch = true, false, false, false
	cloud.Transparency = 1
	cloud.Size = Vector3.new(13, 0.1, 11)
	cloud.CFrame = kit.spot(0, 5, 0)
	local rain = Instance.new("ParticleEmitter")
	rain.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	rain.EmissionDirection = Enum.NormalId.Bottom
	rain.Rate = 90
	rain.Lifetime = NumberRange.new(1.2, 1.8)
	rain.Speed = NumberRange.new(2, 4)
	rain.SpreadAngle = Vector2.new(25, 25)
	rain.RotSpeed = NumberRange.new(-180, 180)
	rain.Size = NumberSequence.new(0.28, 0.05)
	rain.Color = ColorSequence.new(Theme.Color.GoldSoft, Theme.Color.GoldBright)
	rain.LightEmission = 0.9
	rain.Parent = cloud
	cloud.Parent = kit.folder
	rain:Emit(50)
	kit.at(Streak.CLEAR - 0.6, function()
		rain.Enabled = false
	end)
end

local function play(show: { at: number, prize: number, usual: number })
	-- No players: their places are the game's own.
	if kit.isOpen() or not kit.open({}) then
		return
	end
	kit.phase(show.at)
	kit.stage().lamps.show(false)
	setMood(true)
	local words = newWords()
	words.title.Text = "HOUSE PRIZE"
	words.number.Text = tostring(show.usual)
	kit.setShot(2.6, function()
		return {
			kit.spot(-3.4, 0, 1.8).Position,
			kit.spot(3.4, 0, 1.8).Position,
			kit.spot(-3.4, 0, -2).Position,
			kit.spot(0, 1.8, -1).Position,
		}
	end)
	Sfx.play("spotlightHush")
	for beat = 1, 3 do
		kit.at(Streak.POUR_FROM - 0.45 * beat, function()
			Sfx.play("heartbeat")
			slam(words.number, 84)
		end)
	end

	local pile = Instance.new("Model")
	pile.Name = "Pile"
	pile.Parent = kit.folder
	local chips = {}
	for i = 1, CHIPS do
		kit.at(Streak.POUR_FROM + (i - 1) / CHIPS * Streak.POUR_TIME, function()
			local goal = slot(i)
			local chip = kit.newChip(Streak.GOLDEN, goal + Vector3.new(0, FROM, 0))
			chip.Parent = pile
			chips[i] = chip
			local fall = TweenService:Create(
				chip,
				TweenInfo.new(FALL, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ CFrame = goal }
			)
			fall.Completed:Once(function()
				if chip.Parent then
					Sfx.play("chipTick", { at = chip, speed = 0.8 + i / CHIPS * 0.5 })
					words.number.Text =
						tostring(math.floor(show.usual + (show.prize - show.usual) * i / CHIPS + 0.5))
				end
			end)
			fall:Play()
		end)
	end

	kit.at(Streak.SLAM, function()
		local top = chips[CHIPS]
		words.title.Text = "GOLDEN GAME!"
		words.number.Text = `{show.prize} CHIPS`
		words.note.Text = "This game only"
		slam(words.title, 50)
		slam(words.number, 120)
		gild(pile)
		glitter()
		RoomCamera.kick(0.6, 0.5)
		TableFx.shockwave(kit.folder, kit.spot(0, 0.05, 0).Position, RING)
		for _, chip in chips do
			TableFx.hop(chip, 0.6)
		end
		if top then
			TableFx.sparkle(top, 70, Theme.Color.GoldSoft)
			Sfx.win(top)
		end
		Sfx.play("softThump", { volume = 1.3 })
		Sfx.play("confettiPuff")
		Dealer.perform("clap", show.at + Streak.SLAM + 0.1, { yaw = 0 })
	end)
	for ring = 1, 2 do
		kit.at(Streak.SLAM + 0.55 * ring, function()
			TableFx.shockwave(kit.folder, kit.spot(0, 0.05, 0).Position, RING)
			local chip = chips[CHIPS - ring * 4]
			if chip then
				TableFx.sparkle(chip, 35, Theme.Color.GoldSoft)
			end
		end)
	end

	kit.at(Streak.CLEAR, function()
		setMood(false)
		words.holder:Destroy()
		local tray = kit.marker("ChipTray")
		local goal = if tray then tray.Position else kit.spot(0, 0.4, -6).Position
		Sfx.play("chipClatter", { at = goal })
		for i, chip in chips do
			kit.at(Streak.CLEAR + (CHIPS - i) * 0.006, function()
				TableKit.throw(chip, CFrame.new(goal) * UPRIGHT, 0.45, 1, function()
					chip:Destroy()
				end)
			end)
		end
	end)
	kit.at(Streak.GOLDEN_TIME + OVERLAP, kit.close)
end

function GoldenGame.start(roomMap: Instance)
	kit.start(roomMap)
	NetClient.on("Streak_Golden", function(show: any)
		if type(show) == "table" then
			play(show)
		end
	end)
end

return GoldenGame
