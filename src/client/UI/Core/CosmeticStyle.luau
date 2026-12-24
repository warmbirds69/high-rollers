--!strict
-- Draws a player's equipped cosmetics (Config/Cosmetics). The server puts each
-- player's equipped ids in Player attributes (HR_Border, HR_Frame, HR_Title).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)

local CosmeticStyle = {}

-- The item a user has equipped (the default if they aren't in this server).
function CosmeticStyle.item(userId: number, kind: Cosmetics.Kind): Cosmetics.Item
	local player = Players:GetPlayerByUserId(userId)
	local id = player and player:GetAttribute(Cosmetics.ATTRIBUTE[kind])
	return Cosmetics.resolve(kind, id)
end

-- The ids you bought with Credits.
function CosmeticStyle.bought(): { string }
	local text = Players.LocalPlayer:GetAttribute(Cosmetics.BOUGHT_ATTRIBUTE)
	return if type(text) == "string" and text ~= "" then string.split(text, ",") else {}
end

function CosmeticStyle.colors(item: Cosmetics.Item): { Color3 }
	local result = {}
	for _, hex in item.colors do
		table.insert(result, Color3.fromHex(hex))
	end
	return result
end

-- Paints a Frame's background or a UIStroke's colour with the item: one colour, or a
-- diagonal gradient (a UIGradient child named HR_Gradient) for items with more.
function CosmeticStyle.paint(target: Instance, item: Cosmetics.Item)
	local colors = CosmeticStyle.colors(item)
	local property = if target:IsA("UIStroke")
		then "Color"
		elseif target:IsA("TextLabel") then "TextColor3"
		else "BackgroundColor3"
	local gradient = target:FindFirstChild("HR_Gradient")
	if #colors >= 2 then
		(target :: any)[property] = Color3.new(1, 1, 1)
		if not gradient then
			local created = Instance.new("UIGradient")
			created.Name = "HR_Gradient"
			created.Rotation = 45
			created.Parent = target
			gradient = created
		end
		local points = {}
		for i, color in colors do
			table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color))
		end
		(gradient :: UIGradient).Color = ColorSequence.new(points)
	else
		if gradient then
			gradient:Destroy()
		end
		if colors[1] then
			(target :: any)[property] = colors[1]
		end
	end
end

-- Calls fn(item) now and whenever the user's item of that kind changes.
-- Returns a function that stops watching.
function CosmeticStyle.watch(userId: number, kind: Cosmetics.Kind, fn: (Cosmetics.Item) -> ()): () -> ()
	fn(CosmeticStyle.item(userId, kind))
	local player = Players:GetPlayerByUserId(userId)
	if not player then
		return function() end
	end
	local conn = player:GetAttributeChangedSignal(Cosmetics.ATTRIBUTE[kind]):Connect(function()
		fn(CosmeticStyle.item(userId, kind))
	end)
	return function()
		conn:Disconnect()
	end
end

return CosmeticStyle
