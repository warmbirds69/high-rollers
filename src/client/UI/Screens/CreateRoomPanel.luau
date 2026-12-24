--!nonstrict
-- Create a room, from the menu or from inside another room. The server filters the name, opens a new private server of the
-- Room place, saves its record and teleports the creator there as host.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Limits = require(ReplicatedStorage.Shared.Config.Limits)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Style = require(script.Parent.Parent.Core.Style)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local Toggle = require(script.Parent.Parent.Components.Toggle)
local Chip = require(script.Parent.Parent.Components.Chip)
local TextField = require(script.Parent.Parent.Components.TextField)

local CreateRoomPanel = {}

function CreateRoomPanel.new(): Panel.Panel
	local panel = Panel.new({
		title = "Create a room",
		art = "create",
		subtitle = "You'll be the host, in the gold seat.",
		width = 460,
		maxHeight = 520,
	})

	local env = Environments.byId[Environments.default]

	Panel.section("Room name", 1).Parent = panel.Body
	local name = TextField.new({
		placeholder = "What's the room about?",
		maxLength = Limits.Room.TopicMaxLength,
		layoutOrder = 2,
	})
	name.Instance.Parent = panel.Body

	local roomChip = Chip.new({ text = env.displayName, tone = "gold", icon = "armchair" })
	Panel.field(
		"Room",
		`{env.tableSeats} table seats and {env.audienceSpots} audience spots.`,
		roomChip.Instance,
		3
	).Parent =
		panel.Body

	local privateToggle = Toggle.new(false)
	Panel.field("Private room", "Only people with the room code can join.", privateToggle.Instance, 4).Parent =
		panel.Body

	local errorLabel = Style.text("Meta", "", {
		Name = "Error",
		LayoutOrder = 5,
		TextColor3 = Theme.Color.DangerSoft,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Visible = false,
	})
	errorLabel.Parent = panel.Body

	local create = Button.new({
		text = "Create room",
		variant = "primary",
		size = "large",
		art = "create",
		width = UDim.new(1, 0),
		layoutOrder = 6,
	})
	create.Instance.Parent = panel.Body

	local working = false

	local function showError(message: string?)
		errorLabel.Text = message or ""
		errorLabel.Visible = message ~= nil
	end

	local function refresh()
		local length = utf8.len(name:getText()) or 0
		create:setDisabled(not working and length < Limits.Room.NameMinLength)
	end

	local function setWorking(value: boolean, text: string?)
		working = value
		create:setLoading(value)
		create:setText(text or "Create room")
		name:setDisabled(value)
		privateToggle:setDisabled(value)
		refresh()
	end

	local function submit()
		if working or (utf8.len(name:getText()) or 0) < Limits.Room.NameMinLength then
			return
		end
		showError(nil)
		setWorking(true, "Creating")
		local result =
			NetClient.invoke("Room_Create", { name = name:getText(), private = privateToggle:get() })
		if result == nil then
			setWorking(false)
			showError("Too many requests. Wait a moment and try again.")
		elseif result.ok then
			setWorking(true, "Taking you there")
		else
			setWorking(false)
			showError(result.message)
		end
	end

	create.Activated:Connect(submit)
	name.Submitted:Connect(submit)
	name.Changed:Connect(function()
		showError(nil)
		refresh()
	end)
	NetClient.on("Teleport_Failed", function()
		if working then
			setWorking(false)
		end
	end)
	refresh()

	return panel
end

return CreateRoomPanel
