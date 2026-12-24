--!nonstrict
-- Your emote plays (chip-shop "uses" items) as buttons on the left rail,
-- each with a badge of plays left. A button appears once you own plays and goes when
-- they run out. Emote Wheel owners get one Emotes button (or G) that opens the wheel
-- instead. Clicking plays one for the whole room (Shop_Use; the server checks it).
-- While you hold a drink, clicking or tapping any empty part of the screen (not the UI,
-- not a player) takes a free chug (Shop_Sip), and Q raises a toast (Shop_Toast).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local EmoteWheel = require(script.Parent.Parent.UI.Screens.EmoteWheel)
local Toast = require(script.Parent.Parent.UI.Components.Toast)
local PlayerPicker = require(script.Parent.PlayerPicker)
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local ReactionRail = {}

-- Rail art and caption per emote pack.
local LOOK: { [string]: { art: string, label: string } } = {
	reaction_confetti = { art = "star", label = "Confetti" },
	reaction_applause = { art = "hand", label = "Clap" },
	reaction_hearts = { art = "smile", label = "Hearts" },
	reaction_sick = { art = "sick", label = "Sick" },
}
local ORDER_FROM = 20 -- after the room's own rail buttons

function ReactionRail.start(rail)
	local player = Players.LocalPlayer
	local buttons = {}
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

	local function toggleWheel()
		EmoteWheel.toggle(play)
	end

	local wheelShown = false
	local function refresh()
		local wheel = Passes.owns(player, "emotes")
		if wheel and not wheelShown then
			wheelShown = true
			local button = rail:add("EmoteWheel", "smile", "Emotes", "Emote Wheel (G)", ORDER_FROM)
			button.Activated:Connect(toggleWheel)
		end
		local left = SessionShop.decodeUses(player:GetAttribute(SessionShop.USES_ATTRIBUTE))
		for i, item in SessionShop.items do
			if item.kind == "uses" then
				local count = if wheel then 0 else left[item.id] or 0
				local button = buttons[item.id]
				if count > 0 and not button then
					local look = LOOK[item.id] or { art = "star", label = item.name }
					button = rail:add(`Use_{item.id}`, look.art, look.label, item.name, ORDER_FROM + i)
					button.Activated:Connect(function()
						play(item)
					end)
					buttons[item.id] = button
				elseif count <= 0 and button then
					rail:remove(`Use_{item.id}`)
					buttons[item.id] = nil
					button = nil
				end
				if button then
					button:setBadge(count)
				end
			end
		end
	end

	player:GetAttributeChangedSignal(SessionShop.USES_ATTRIBUTE):Connect(refresh)
	for _, pass in Passes.list do
		player:GetAttributeChangedSignal(pass.attribute):Connect(refresh)
	end
	refresh()

	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.G and Passes.owns(player, "emotes") then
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
