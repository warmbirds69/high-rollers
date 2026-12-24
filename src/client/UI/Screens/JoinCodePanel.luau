--!nonstrict
-- Lounge: join a room with its 6-character code.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local JoinCode = require(ReplicatedStorage.Shared.Room.JoinCode)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Style = require(script.Parent.Parent.Core.Style)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local TextField = require(script.Parent.Parent.Components.TextField)

local JoinCodePanel = {}

function JoinCodePanel.new(): Panel.Panel
	local panel = Panel.new({
		title = "Join with a code",
		art = "key",
		subtitle = "Ask the host for the room code shown at the top of their screen.",
		width = 420,
		maxHeight = 360,
	})

	local code = TextField.new({
		placeholder = "Room code, e.g. K7M2QA",
		maxLength = JoinCode.Length,
		uppercase = true,
		showCounter = false,
		layoutOrder = 1,
	})
	code.Instance.Parent = panel.Body

	local errorLabel = Style.text("Meta", "", {
		Name = "Error",
		LayoutOrder = 2,
		TextColor3 = Theme.Color.DangerSoft,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Visible = false,
	})
	errorLabel.Parent = panel.Body

	local join = Button.new({
		text = "Join room",
		variant = "primary",
		size = "large",
		icon = "door-open",
		width = UDim.new(1, 0),
		layoutOrder = 3,
	})
	join.Instance.Parent = panel.Body

	local working = false

	local function showError(message: string?)
		errorLabel.Text = message or ""
		errorLabel.Visible = message ~= nil
	end

	local function refresh()
		join:setDisabled(not working and JoinCode.normalize(code:getText()) == nil)
	end

	local function setWorking(value: boolean, text: string?)
		working = value
		join:setLoading(value)
		join:setText(text or "Join room")
		code:setDisabled(value)
		refresh()
	end

	local function submit()
		if working or JoinCode.normalize(code:getText()) == nil then
			return
		end
		showError(nil)
		setWorking(true, "Finding room")
		local result = NetClient.invoke("Room_JoinByCode", code:getText())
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

	join.Activated:Connect(submit)
	code.Submitted:Connect(submit)
	code.Changed:Connect(function()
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

return JoinCodePanel
