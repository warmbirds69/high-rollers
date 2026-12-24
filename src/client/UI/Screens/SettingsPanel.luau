--!nonstrict
-- Settings panel, opened from the top bar menu.
-- Changes are requests: the server validates them, stores them on the player and
-- the UI updates from the accepted values (never from the local guess).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Limits = require(ReplicatedStorage.Shared.Config.Limits)
local Style = require(script.Parent.Parent.Core.Style)
local Panel = require(script.Parent.Parent.Components.Panel)
local Dropdown = require(script.Parent.Parent.Components.Dropdown)
local Toggle = require(script.Parent.Parent.Components.Toggle)
local Chip = require(script.Parent.Parent.Components.Chip)
local SettingsController = require(script.Parent.Parent.Parent.Controllers.SettingsController)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

local SettingsPanel = {}

local function percent(scale: number): string
	return `{math.floor(scale * 100 + 0.5)}%`
end

function SettingsPanel.new(): Panel.Panel
	local panel = Panel.new({
		title = "Settings",
		art = "settings",
		subtitle = "Display and voice for this visit.",
		width = 440,
		maxHeight = 520,
	})

	local current = SettingsController.current()

	local scaleOptions = {}
	for _, scale in Limits.Settings.UiScaleOptions do
		table.insert(scaleOptions, { value = tostring(scale), label = percent(scale) })
	end
	local sizeDropdown = Dropdown.new({
		options = scaleOptions,
		selected = tostring(current.uiScale),
		width = 120,
	})
	local motionToggle = Toggle.new(current.reducedMotion)
	local followToggle = Toggle.new(current.followSpeakers)
	local soundToggle = Toggle.new(current.roomSound)
	local potatoToggle = Toggle.new(current.potatoMode)

	Panel.section("Display", 1).Parent = panel.Body
	Panel.field("Interface size", "Scales every panel and button.", sizeDropdown.Instance, 2).Parent =
		panel.Body
	Panel.field("Reduce motion", "Turns off slides, fades and spinners.", motionToggle.Instance, 3).Parent =
		panel.Body

	Panel.field(
		"Camera follows speakers",
		"In rooms, cut to whoever is talking. Off: always the full room view.",
		followToggle.Instance,
		4
	).Parent =
		panel.Body
	Panel.field("Room music", "Quiet music and background sounds in rooms.", soundToggle.Instance, 5).Parent =
		panel.Body

	Panel.field(
		"Potato mode",
		"Simpler graphics for slow phones and PCs. Only changes your screen.",
		potatoToggle.Instance,
		6
	).Parent =
		panel.Body

	Panel.section("Voice", 7).Parent = panel.Body
	local voiceChip = Chip.new({ text = "Checking", tone = "neutral", icon = "mic" })
	local voiceRow =
		Panel.field("Roblox voice chat", VoiceController.describe("checking"), voiceChip.Instance, 8)
	voiceRow.Parent = panel.Body
	VoiceController.Status:observe(function(status)
		local hint = voiceRow:FindFirstChild("Hint", true)
		if hint and hint:IsA("TextLabel") then
			hint.Text = VoiceController.describe(status)
		end
		if status == "available" then
			voiceChip:setText("On")
			voiceChip:setTone("purple")
		elseif status == "unavailable" then
			voiceChip:setText("Unavailable")
			voiceChip:setTone("neutral")
		elseif status == "error" then
			voiceChip:setText("Unknown")
			voiceChip:setTone("danger")
		end
	end)

	Style.text("Meta", `Signed in as @{Players.LocalPlayer.Name}`, {
		LayoutOrder = 9,
		TextColor3 = Theme.Color.TextMuted,
	}).Parent =
		panel.Body

	local function send(overrides: {
		uiScale: number?,
		reducedMotion: boolean?,
		followSpeakers: boolean?,
		roomSound: boolean?,
		potatoMode: boolean?,
	})
		local now = SettingsController.current()
		SettingsController.request({
			uiScale = overrides.uiScale or now.uiScale,
			reducedMotion = if overrides.reducedMotion ~= nil
				then overrides.reducedMotion
				else now.reducedMotion,
			followSpeakers = if overrides.followSpeakers ~= nil
				then overrides.followSpeakers
				else now.followSpeakers,
			roomSound = if overrides.roomSound ~= nil then overrides.roomSound else now.roomSound,
			potatoMode = if overrides.potatoMode ~= nil then overrides.potatoMode else now.potatoMode,
		})
	end

	sizeDropdown.Changed:Connect(function(value)
		send({ uiScale = tonumber(value) })
	end)
	motionToggle.Changed:Connect(function(value)
		send({ reducedMotion = value })
	end)
	followToggle.Changed:Connect(function(value)
		send({ followSpeakers = value })
	end)
	soundToggle.Changed:Connect(function(value)
		send({ roomSound = value })
	end)
	potatoToggle.Changed:Connect(function(value)
		send({ potatoMode = value })
	end)

	-- Reflect what the server accepted (also corrects the controls if a request was refused).
	local player = Players.LocalPlayer
	local function sync()
		local accepted = SettingsController.current()
		sizeDropdown:set(tostring(accepted.uiScale))
		motionToggle:set(accepted.reducedMotion)
		followToggle:set(accepted.followSpeakers)
		soundToggle:set(accepted.roomSound)
		potatoToggle:set(accepted.potatoMode)
	end
	player:GetAttributeChangedSignal("HR_UiScale"):Connect(sync)
	player:GetAttributeChangedSignal("HR_ReducedMotion"):Connect(sync)
	player:GetAttributeChangedSignal("HR_FollowSpeakers"):Connect(sync)
	player:GetAttributeChangedSignal("HR_RoomSound"):Connect(sync)
	player:GetAttributeChangedSignal("HR_PotatoMode"):Connect(sync)

	return panel
end

return SettingsPanel
