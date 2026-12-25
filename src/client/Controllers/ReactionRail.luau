--!nonstrict
-- The Emotes button on the left rail (or G), which opens the Emote Wheel for everyone.
-- Picking an emote plays it for the whole room (Shop_Use; the server checks it).
-- While you hold a drink, clicking or tapping any empty part of the screen (not the UI,
-- not a player) takes a free chug (Shop_Sip), and Q raises a toast (Shop_Toast).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local EmoteWheel = require(script.Parent.Parent.UI.Screens.EmoteWheel)
local Toast = require(script.Parent.Parent.UI.Components.Toast)
local PlayerPicker = require(script.Parent.PlayerPicker)
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local ReactionRail = {}

local ORDER = 20 -- after the room's own rail buttons

function ReactionRail.start(rail)
	local player = Players.LocalPlayer
	local busy = false

	local function play(item)
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			local ok, result = pcall(NetClient.invoke, "Shop_Use", { itemId = item.id })
			busy = false
			if not (ok and type(result) == "table" and result.ok) then
				local message = if ok
						and type(result) == "table"
						and type(result.message) == "string"
					then result.message
					else "That didn't work. Try again in a moment."
				Toast.show(message, "error", 3)
			end
		end)
	end

	task.spawn(EmoteWheel.preload)
	local function toggleWheel()
		EmoteWheel.toggle(play)
	end

	rail:add("EmoteWheel", "smile", "Emotes", "Emote Wheel (G)", ORDER).Activated:Connect(toggleWheel)

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.G then
			toggleWheel()
		end
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed or player:GetAttribute(SessionShop.ATTRIBUTE.drink) == nil then
			return
		end
		if input.KeyCode == Enum.KeyCode.Q then
			NetClient.fire("Shop_Toast")
			return
		end
		local kind = input.UserInputType
		if kind ~= Enum.UserInputType.MouseButton1 and kind ~= Enum.UserInputType.Touch then
			return
		end
		-- Viewport space, as PlayerPicker.playerAt expects (touch positions skip the top bar inset).
		local at = if kind == Enum.UserInputType.MouseButton1
			then UserInputService:GetMouseLocation()
			else Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
		if PlayerPicker.playerAt(at) then
			return -- that click opens the player's card
		end
		NetClient.fire("Shop_Sip")
	end)
end

return ReactionRail
