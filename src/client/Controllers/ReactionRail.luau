--!nonstrict
-- Your reaction and Toast plays (chip-shop "uses" items) as buttons on the left rail,
-- each with a badge of plays left. A button appears once you own plays and goes when
-- they run out. Clicking plays one for the whole room (Shop_Use; the server checks it).
-- While you hold a drink there is also a Drink button: a free gulp (Shop_Sip).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Toast = require(script.Parent.Parent.UI.Components.Toast)

local ReactionRail = {}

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

	local function refresh()
		local left = SessionShop.decodeUses(player:GetAttribute(SessionShop.USES_ATTRIBUTE))
		for i, item in SessionShop.items do
			if item.kind == "uses" then
				local count = left[item.id] or 0
				local button = buttons[item.id]
				if count > 0 and not button then
					button = rail:add(`Use_{item.id}`, item.icon or "star", item.name, ORDER_FROM + i)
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
	refresh()

	local drinkButton = nil
	local function refreshDrink()
		local holding = player:GetAttribute(SessionShop.ATTRIBUTE.drink) ~= nil
		if holding and not drinkButton then
			drinkButton = rail:add("Drink", "circle-check", "Drink", ORDER_FROM)
			drinkButton.Activated:Connect(function()
				NetClient.fire("Shop_Sip")
			end)
		elseif not holding and drinkButton then
			rail:remove("Drink")
			drinkButton = nil
		end
	end
	player:GetAttributeChangedSignal(SessionShop.ATTRIBUTE.drink):Connect(refreshDrink)
	refreshDrink()
end

return ReactionRail
