--!nonstrict
-- Create a room, from the menu or from inside another room. The server filters the name, opens a new private server of the
-- Room place, saves its record and teleports the creator there as host.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Limits = require(ReplicatedStorage.Shared.Config.Limits)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Style = require(script.Parent.Parent.Core.Style)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local Toggle = require(script.Parent.Parent.Components.Toggle)
local TextField = require(script.Parent.Parent.Components.TextField)

local CreateRoomPanel = {}

local PICTURE_H = 170
-- A phone is wide and short: the picture goes beside the fields there, so the Create button needs no scrolling.
local PHONE_WIDTH = 680
local PHONE_ROW_H = 150

-- The room you are about to open: its picture with its name and size along the bottom.
local function roomPicture(env: Environments.Environment, size: UDim2, order: number): Frame
	return Create("Frame", {
		Name = "Room",
		BackgroundColor3 = Theme.Color.PurpleDeep,
		Size = size,
		LayoutOrder = order,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(2),
			Create("ImageLabel", {
				Name = "Picture",
				BackgroundTransparency = 1,
				Image = if env.picture ~= 0 then `rbxassetid://{env.picture}` else "",
				ScaleType = Enum.ScaleType.Crop,
				Size = UDim2.fromScale(1, 1),
				Children = { Style.corner(Theme.Radius.Card) },
			}),
			Create("Frame", {
				Name = "Shade",
				BackgroundColor3 = Theme.Color.Base,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 2,
				Children = {
					Style.corner(Theme.Radius.Card),
					Chunky.rim(Theme.Color.Gold),
					Create("UIGradient", {
						Rotation = 90,
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 1),
							NumberSequenceKeypoint.new(0.5, 1),
							NumberSequenceKeypoint.new(1, 0.1),
						}),
					}),
				},
			}),
			Create("Frame", {
				Name = "Words",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 3,
				Children = {
					Style.padding(10, 14),
					Style.list(
						Enum.FillDirection.Vertical,
						0,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Bottom
					),
					Style.text("Heading", env.displayName, {
						LayoutOrder = 1,
						TextColor3 = Theme.Color.GoldSoft,
						Children = { Chunky.ink() },
					}),
					Style.text(
						"Meta",
						`{env.tableSeats} table seats and {env.audienceSpots} audience spots`,
						{ LayoutOrder = 2, TextColor3 = Theme.Color.Text }
					),
				},
			}),
		},
	})
end

function CreateRoomPanel.new(): Panel.Panel
	local phone = Viewport.isPhone()
	local panel = Panel.new({
		title = "Create a room",
		art = "create",
		subtitle = "You'll be the host, in the gold seat.",
		width = if phone then PHONE_WIDTH else 460,
		maxHeight = 560,
		keepOpen = true, -- a stray tap must not lose the name you typed
	})

	local env = Environments.byId[Environments.default]

	-- Where the name and private switch go: the body itself, or the right half of a row beside the picture.
	local fields: GuiObject = panel.Body
	if phone then
		fields = Create("Frame", {
			Name = "Fields",
			BackgroundTransparency = 1,
			Size = UDim2.new(0.5, -Theme.Space.M / 2, 1, 0),
			LayoutOrder = 2,
			Children = {
				Style.list(
					Enum.FillDirection.Vertical,
					Theme.Space.M,
					Enum.HorizontalAlignment.Left,
					Enum.VerticalAlignment.Center
				),
			},
		})
		Create("Frame", {
			Name = "Row",
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, PHONE_ROW_H),
			LayoutOrder = 1,
			Children = {
				Style.list(Enum.FillDirection.Horizontal, Theme.Space.M),
				roomPicture(env, UDim2.new(0.5, -Theme.Space.M / 2, 1, 0), 1),
				fields,
			},
			Parent = panel.Body,
		})
	else
		roomPicture(env, UDim2.new(1, 0, 0, PICTURE_H), 3).Parent = panel.Body
	end

	Panel.section("Room name", 1).Parent = fields
	local name = TextField.new({
		placeholder = "What's the room about?",
		maxLength = Limits.Room.TopicMaxLength,
		layoutOrder = 2,
	})
	name.Instance.Parent = fields

	local privateToggle = Toggle.new(false)
	Panel.field("Private room", "Only people with the room code can join.", privateToggle.Instance, 4).Parent =
		fields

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
