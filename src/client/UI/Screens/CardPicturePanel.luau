--!nonstrict
-- "Card picture": put a Roblox picture on the back of your Gold Deck (VIP and Pictures passes),
-- or go back to plain gold. The server checks everything again (CardPictures).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardDecks = require(ReplicatedStorage.Shared.Config.CardDecks)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Button = require(script.Parent.Parent.Components.Button)
local Panel = require(script.Parent.Parent.Components.Panel)
local PicturePicker = require(script.Parent.Parent.Components.PicturePicker)
local PlayingCard = require(script.Parent.Parent.Components.PlayingCard)
local Toast = require(script.Parent.Parent.Components.Toast)
local PanelHost = require(script.Parent.PanelHost)

local CardPicturePanel = {}

local CARD_W = 96
local ID = "cards_vipgold"

local panel: Panel.Panel? = nil
local picker, use, plain, preview = nil, nil, nil, nil
local saving = false

-- The card as it will look: the picked picture, or what is on it now.
local function refresh()
	if not use then
		return
	end
	local now = CardDecks.pictureOf(Players.LocalPlayer.UserId)
	local picked = picker and picker:get()
	use:setDisabled(saving or not picked or picked == now)
	plain:setDisabled(saving or not now)
	preview:ClearAllChildren()
	local card = PlayingCard.new(nil, CARD_W, nil, CardDecks.get(ID, picked or now))
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Parent = preview
end

local function save(image: number)
	if saving then
		return
	end
	saving = true
	refresh()
	local ok, result = pcall(NetClient.invoke, "Deck_SetPicture", image)
	saving = false
	if ok and type(result) == "table" and result.ok then
		if image ~= 0 then
			PicturePicker.remember(image)
		end
		Toast.show(
			if image ~= 0 then "It's on the back of your cards." else "Your deck is plain gold again.",
			"success",
			3
		)
		if PanelHost.current() == panel then
			PanelHost.hide()
		end
	else
		local message = ok and type(result) == "table" and result.message
		Toast.show(message or "That picture couldn't be used. Try again in a moment.", "error", 4)
	end
	refresh()
end

local function getPanel(): Panel.Panel
	if panel then
		return panel
	end
	local p = Panel.new({
		title = "Card picture",
		subtitle = "The same picture goes on the back of all your cards.",
		width = 420,
		keepOpen = true,
	})
	preview = Create("Frame", {
		Name = "Preview",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, CARD_W * 1.4 + 12),
		LayoutOrder = 1,
		Parent = p.Body,
	})
	Style.text("Meta", "You can change it once a minute. The host and mods can take it off.", {
		LayoutOrder = 3,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextWrapped = true,
		Parent = p.Body,
	})
	use = Button.new({
		text = "Put it on my cards",
		variant = "primary",
		width = UDim.new(0.5, -4),
		layoutOrder = 2,
	})
	use.Activated:Connect(function()
		local id = picker and picker:get()
		if id then
			save(id)
		end
	end)
	plain =
		Button.new({ text = "Plain gold", variant = "secondary", width = UDim.new(0.5, -4), layoutOrder = 1 })
	plain.Activated:Connect(function()
		save(0)
	end)
	Create("Frame", {
		Name = "Buttons",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, Theme.Size.ControlHeight),
		LayoutOrder = 4,
		Children = { Style.list(Enum.FillDirection.Horizontal, 8), plain.Instance, use.Instance },
		Parent = p.Body,
	})
	CardDecks.Changed:Connect(function()
		if PanelHost.current() == p then
			refresh()
		end
	end)
	panel = p
	return p
end

function CardPicturePanel.open()
	if PicturePicker.access() ~= "open" then
		Toast.show("Card pictures come with the Pictures pass, in the Robux shop.", "info", 4)
		return
	end
	local p = getPanel()
	if picker then
		picker.Instance:Destroy()
	end
	picker = PicturePicker.new(nil, 2)
	picker.Changed:Connect(refresh)
	picker.Instance.Parent = p.Body
	refresh()
	PanelHost.show(p)
end

return CardPicturePanel
