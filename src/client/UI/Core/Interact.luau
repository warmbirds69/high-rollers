--!strict
-- Wires hover, press and focus states onto any GuiButton, for mouse, touch and gamepad.
-- Components use it to drive their own visuals; nothing here decides what a button does.

local Create = require(script.Parent.Create)

export type Handlers = {
	hover: ((boolean) -> ())?,
	press: ((boolean) -> ())?,
	focus: ((boolean) -> ())?,
}

local Interact = {}

-- One shared, invisible selection image: components draw their own focus ring.
local emptySelection: Frame = Create("Frame", {
	Name = "HR_NoSelectionImage",
	BackgroundTransparency = 1,
	Size = UDim2.fromScale(0, 0),
})

local PRESS_INPUTS = {
	[Enum.UserInputType.MouseButton1] = true,
	[Enum.UserInputType.Touch] = true,
}

function Interact.attach(button: GuiButton, handlers: Handlers)
	button.AutoButtonColor = false
	button.Selectable = true
	button.SelectionImageObject = emptySelection

	local hovering, pressing, focused = false, false, false

	local function setHover(v: boolean)
		if hovering ~= v then
			hovering = v
			if handlers.hover then
				handlers.hover(v)
			end
		end
	end
	local function setPress(v: boolean)
		if pressing ~= v then
			pressing = v
			if handlers.press then
				handlers.press(v)
			end
		end
	end
	local function setFocus(v: boolean)
		if focused ~= v then
			focused = v
			if handlers.focus then
				handlers.focus(v)
			end
		end
	end

	button.MouseEnter:Connect(function()
		setHover(true)
	end)
	button.MouseLeave:Connect(function()
		setHover(false)
		setPress(false)
	end)
	button.InputBegan:Connect(function(input: InputObject)
		if PRESS_INPUTS[input.UserInputType] or input.KeyCode == Enum.KeyCode.ButtonA then
			setPress(true)
		end
	end)
	button.InputEnded:Connect(function(input: InputObject)
		if PRESS_INPUTS[input.UserInputType] or input.KeyCode == Enum.KeyCode.ButtonA then
			setPress(false)
		end
	end)
	button.SelectionGained:Connect(function()
		setFocus(true)
	end)
	button.SelectionLost:Connect(function()
		setFocus(false)
		setPress(false)
	end)
end

return Interact
