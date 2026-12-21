--!nonstrict
-- Top bar in Roblox's top row, right of the Roblox buttons (as in the references).
-- Placed inside Layers.topBarArea(), which follows GuiService.TopbarInset.
-- Only controls that work today are shown:
--   [menu | voice status]   [players: live count]
-- Servers (Milestone 4) and chat (Milestone 6) are added by those milestones.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Layers = require(script.Parent.Parent.Core.Layers)
local Icons = require(script.Parent.Parent.Core.Icons)
local IconButton = require(script.Parent.Parent.Components.IconButton)
local Tooltip = require(script.Parent.Parent.Components.Tooltip)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

local TopBar = {}

export type TopBar = {
	Instance: Frame,
	MenuActivated: Signal.Signal<>,
	setMenuOpen: (self: TopBar, open: boolean) -> (),
}

local PILL_HEIGHT = 44

local function pill(name: string, order: number, children: { Instance }): Frame
	return Create("Frame", {
		Name = name,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = Theme.Transparency.Panel,
		Size = UDim2.fromOffset(0, PILL_HEIGHT),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = order,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.stroke(Theme.Color.Line),
			Style.padding(0, 2),
			Style.list(
				Enum.FillDirection.Horizontal,
				2,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			table.unpack(children),
		},
	})
end

function TopBar.new(): TopBar
	local menuActivated = Signal.new() :: Signal.Signal<>

	local menu =
		IconButton.new({ icon = "menu", accessibleName = "Menu", variant = "ghost", layoutOrder = 1 })
	menu.Instance.Size = UDim2.fromOffset(PILL_HEIGHT - 4, PILL_HEIGHT - 4)
	local menuCorner = menu.Instance:FindFirstChildOfClass("UICorner")
	if menuCorner then
		menuCorner.CornerRadius = UDim.new(1, 0)
	end
	Tooltip.attach(menu.Instance, "Menu")
	menu.Activated:Connect(function()
		menuActivated:Fire()
	end)

	-- Voice status is an indicator, not a button: Roblox owns the mic controls.
	local voiceIcon = Style.icon("mic-off", 20, Theme.Color.TextMuted, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
	})
	local voice: Frame = Create("Frame", {
		Name = "VoiceStatus",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(PILL_HEIGHT - 4, PILL_HEIGHT - 4),
		LayoutOrder = 2,
		Children = { voiceIcon },
	})
	local voiceTip = Tooltip.attach(voice, VoiceController.describe("checking"))
	VoiceController.Status:observe(function(status)
		local available = status == "available"
		voiceIcon.ImageColor3 = if available then Theme.Color.Text else Theme.Color.TextMuted
		Icons.apply(voiceIcon, if available then "mic" else "mic-off")
		voiceTip:setText(VoiceController.describe(status))
	end)

	local countLabel = Style.text("BodyStrong", "0", { Name = "Count", LayoutOrder = 2 })
	local playersPill = pill("Players", 2, {
		Style.spacer(10, 1, 0),
		Style.icon("users", 18, Theme.Color.Text, { LayoutOrder = 1 }),
		countLabel,
		Style.spacer(12, 1, 3),
	})
	Tooltip.attach(playersPill, "Players in this server")
	local function updateCount()
		countLabel.Text = tostring(#Players:GetPlayers())
	end
	Players.PlayerAdded:Connect(updateCount)
	Players.PlayerRemoving:Connect(function()
		-- PlayerRemoving fires before the player leaves the list.
		task.defer(updateCount)
	end)
	updateCount()

	local root: Frame = Create("Frame", {
		Name = "TopBar",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.new(1, -16, 0, PILL_HEIGHT),
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				Theme.Space.S,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			pill("Main", 1, { menu.Instance, voice }),
			playersPill,
		},
		Parent = Layers.topBarArea(),
	})
	Layers.applyScale(root, 1)

	local self = { Instance = root, MenuActivated = menuActivated } :: TopBar

	function self:setMenuOpen(open: boolean)
		menu:setVariant(if open then "active" else "ghost")
	end

	return self
end

return TopBar
