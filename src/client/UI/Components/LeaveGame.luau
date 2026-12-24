--!strict
-- The Leave game button, the same in every table game. It takes two presses, so nobody
-- leaves by accident. You stay in your seat; an AI player plays your spot on.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Button = require(script.Parent.Button)
local Toast = require(script.Parent.Toast)

local LeaveGame = {}

local TEXT = "Leave game"
local CONFIRM_TIME = 3
LeaveGame.WIDTH = 124

function LeaveGame.new(layoutOrder: number): Button.Button
	local button = Button.new({
		text = TEXT,
		variant = "secondary",
		layoutOrder = layoutOrder,
		width = UDim.new(0, LeaveGame.WIDTH),
	})
	button.Instance.Name = "LeaveGame"
	local asked = 0 -- counts first presses, so an old timer doesn't cancel a new one
	local confirming = false
	local busy = false

	local function reset()
		confirming = false
		button:setText(TEXT)
	end

	button.Activated:Connect(function()
		if busy then
			return
		end
		if not confirming then
			confirming = true
			asked += 1
			local mine = asked
			button:setText("Tap again")
			task.delay(CONFIRM_TIME, function()
				if confirming and asked == mine then
					reset()
				end
			end)
			return
		end
		reset()
		busy = true
		local ok, result = pcall(NetClient.invoke, "Game_Leave")
		busy = false
		if ok and type(result) == "table" and result.ok then
			Toast.show("You left the game. You're still at the table.", "info", 4)
		else
			local message = if ok and type(result) == "table" then result.message else nil
			Toast.show(message or "Couldn't leave the game. Try again.", "error", 3)
		end
	end)
	return button
end

return LeaveGame
