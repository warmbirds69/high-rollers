--!nonstrict
-- The shop, opened from the room's left rail, the chip pill in the room header or the Club
-- panel. Three shops in one panel, picked at the top:
--   Chip shop     Config/SessionShop, paid with Table Chips: seats, drinks, flair, emotes
--   Credits shop  Config/Cosmetics, paid with Credits: speaking borders, frames, titles
--   Robux shop    Config/Passes, game passes: VIP and the Emote Wheel (Roblox's own prompt)
-- Each item shows its tier, price and state:
--   Buy (asks to confirm: yours for good) · Wear / Worn · Round (drinks: one for everyone at
--   the table) · Buy 5 (emote packs, played from the left rail: ReactionRail)
-- Every purchase is a server request (Shop_Buy, Cosmetics_Buy); the server checks it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MarketplaceService = game:GetService("MarketplaceService")
local RunService = game:GetService("RunService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local CosmeticStyle = require(script.Parent.Parent.Core.CosmeticStyle)
local CosmeticPreview = require(script.Parent.Parent.Components.CosmeticPreview)
local Panel = require(script.Parent.Parent.Components.Panel)
local Tabs = require(script.Parent.Parent.Components.Tabs)
local Button = require(script.Parent.Parent.Components.Button)
local Chip = require(script.Parent.Parent.Components.Chip)
local Toast = require(script.Parent.Parent.Components.Toast)
local DrinkModels = require(script.Parent.Parent.Parent.Controllers.DrinkModels)
local PanelHost = require(script.Parent.PanelHost)

local ShopPanel = {}

local WIDTH = 600
local ROW_H = 84

local TIER_TONE = {
	Common = "neutral",
	Rare = "purple",
	Exclusive = "gold",
	Legendary = "gold",
}

-- Picture per item, or per category; the ring around it carries the item's own colours.
local SWATCH_ART = {
	seat = "seat",
	seat_royal = "crown",
	drink = "drink",
	nameplate = "nametag",
	aura = "aura",
	chips = "chip",
	entrance = "leave",
	reaction_applause = "hand",
	reaction_hearts = "smile",
	reaction_sick = "sick",
}

local panel: Panel.Panel? = nil
local shops = nil -- "chips" | "credits" | "robux"
local tabs: { [string]: any } = {} -- shop id -> its category tabs
local list: Frame? = nil
local busy = false
local confirming: string? = nil -- item id whose Buy button was pressed once
local render: () -> ()

local function roomFolder(): Instance?
	return ReplicatedStorage:FindFirstChild("HR_Room")
end

local function takenBy(item): string?
	if not item.unique then
		return nil
	end
	local folder = roomFolder()
	local name = folder and folder:GetAttribute(`Taken_{item.id}`)
	return if type(name) == "string" then name else nil
end

local function balance(attribute: string): number
	local value = Players.LocalPlayer:GetAttribute(attribute)
	return if type(value) == "number" then value else 0
end

local function idSet(attribute: string): { [string]: boolean }
	local set = {}
	local text = Players.LocalPlayer:GetAttribute(attribute)
	if type(text) == "string" then
		for id in string.gmatch(text, "[^,]+") do
			set[id] = true
		end
	end
	return set
end

local function request(name: string, payload, onOk: (() -> ())?)
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		local ok, result = pcall(NetClient.invoke, name, payload)
		busy = false
		if ok and type(result) == "table" and result.ok then
			if onOk then
				onOk()
			end
		else
			local message = if ok
					and type(result) == "table"
					and type(result.message) == "string"
				then result.message
				else "That didn't work. Try again in a moment."
			Toast.show(message, "error", 3)
		end
		render()
	end)
end

-- The drink itself, in 3D, in place of an icon.
local function drinkPicture(item): GuiObject?
	local drink = DrinkModels.build(item.id, 1)
	if not drink then
		return nil
	end
	DrinkModels.place(drink, CFrame.new())
	DrinkModels.pour(drink, 0)
	local view = Create("ViewportFrame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(44, 44),
		Ambient = Color3.fromRGB(190, 180, 205),
		LightColor = Color3.fromRGB(255, 244, 224),
		LightDirection = Vector3.new(1, -1, 1.5),
	})
	local tall = drink.spec.height + (if drink.foam then 0.3 else 0)
	local camera = Instance.new("Camera")
	camera.FieldOfView = 20
	local middle = Vector3.new(if item.id == "drink_soda" then 0.2 else 0, tall / 2, 0)
	local far = math.max(tall, if item.id == "drink_soda" then 1.9 else 0) * 3.2
	camera.CFrame = CFrame.lookAt(middle + Vector3.new(0, 0.12, -1).Unit * far, middle)
	camera.Parent = view
	view.CurrentCamera = camera
	drink.model.Parent = view
	return view
end

local function swatch(item): Frame
	local frame = Create("Frame", {
		BackgroundColor3 = Theme.Color.CardRaised,
		Size = UDim2.fromOffset(48, 48),
		LayoutOrder = 1,
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	local colors = {}
	for _, h in item.colors do
		table.insert(colors, Color3.fromHex(h))
	end
	local art = SWATCH_ART[item.id] or SWATCH_ART[item.category] or "star"
	local image = (item.category == "drink" and drinkPicture(item))
		or Style.art(art, 38, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
		})
	image.Parent = frame
	local ring = Style.stroke(colors[1] or Theme.Color.Line, 2)
	ring.Parent = frame
	if #colors >= 2 then
		ring.Color = Color3.new(1, 1, 1)
		Create(
			"UIGradient",
			{ Rotation = 45, Color = ColorSequence.new(colors[1], colors[2]), Parent = ring }
		)
	end
	return frame
end

local function actionButton(text: string, variant: string, order: number, run: () -> ())
	local button = Button.new({ text = text, variant = variant, layoutOrder = order })
	button.Activated:Connect(run)
	return button.Instance
end

-- The Buy button of something you keep: the first press asks, the second buys.
local function buyButton(id: string, price: number, have: number, order: number, buy: () -> ())
	local text = ChipRules.format(price)
	local asking = confirming == id
	return actionButton(
		if asking then `Confirm · {text}` else `Buy · {text}`,
		if have >= price then "primary" else "secondary",
		order,
		function()
			if confirming ~= id then
				confirming = id
				render()
				task.delay(4, function()
					if confirming == id then
						confirming = nil
						render()
					end
				end)
				return
			end
			confirming = nil
			buy()
		end
	)
end

local function newActions(): Frame
	return Create("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.5, 0),
		Size = UDim2.fromOffset(0, Theme.Size.ControlHeight),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Right,
				Enum.VerticalAlignment.Center
			),
		},
	})
end

-- One shop row: picture, name with tags, a line of text, and the buttons.
local function card(props): Frame
	return Create("Frame", {
		Name = props.id,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, ROW_H),
		LayoutOrder = props.order,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(2),
			Chunky.rim(if props.worn then Theme.Color.Gold else nil),
			Create("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(14, 0),
				Size = UDim2.new(1, -260, 1, 0),
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						12,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					props.picture,
					Create("Frame", {
						BackgroundTransparency = 1,
						Size = UDim2.new(1, -60, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						LayoutOrder = 2,
						Children = {
							Style.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Left),
							props.tags,
							Style.text("Meta", props.description, {
								LayoutOrder = 2,
								AutomaticSize = Enum.AutomaticSize.Y,
								Size = UDim2.new(1, 0, 0, 0),
								TextWrapped = true,
							}),
						},
					}),
				},
			}),
			props.actions,
		},
	})
end

local function newTags(name: GuiObject, tier: string?): Frame
	return Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 20),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = 1,
		Children = {
			Style.list(
				Enum.FillDirection.Horizontal,
				6,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			name,
			if tier
				then Chip.new({ text = tier, tone = TIER_TONE[tier] or "neutral", layoutOrder = 2 }).Instance
				else nil,
		},
	})
end

local function chipRow(item, order: number, owned: boolean, worn: boolean): Frame
	local actions = newActions()
	local isWorn = SessionShop.isWorn(item.category)
	local have = balance("HR_Chips")
	local price = ChipRules.format(item.price)

	if item.kind == "uses" then
		-- Packs of plays; you fire them from the buttons on the left of the screen.
		local left =
			SessionShop.decodeUses(Players.LocalPlayer:GetAttribute(SessionShop.USES_ATTRIBUTE))[item.id]
		if left and left > 0 then
			Chip.new({ text = `{left} left`, tone = "purple", layoutOrder = 1 }).Instance.Parent = actions
		end
		actionButton(
			`Buy {item.uses or 1} · {price}`,
			if have >= item.price then "primary" else "secondary",
			2,
			function()
				request("Shop_Buy", { itemId = item.id }, function()
					Toast.show(`{item.name} added to the buttons on the left`, "success", 3)
				end)
			end
		).Parent =
			actions
	else
		if owned then
			if isWorn then
				if worn then
					actionButton("Worn", "secondary", 2, function()
						request("Shop_Equip", { category = item.category, itemId = "" })
					end).Parent =
						actions
				else
					actionButton("Wear", "primary", 2, function()
						request("Shop_Equip", { category = item.category, itemId = item.id })
					end).Parent =
						actions
				end
			end
		elseif takenBy(item) then
			Chip.new({ text = `Taken by {takenBy(item)}`, tone = "neutral", layoutOrder = 2 }).Instance.Parent =
				actions
		elseif item.kind == "keep" then
			buyButton(item.id, item.price, have, 2, function()
				request("Shop_Buy", { itemId = item.id })
			end).Parent =
				actions
		else
			actionButton(
				`Buy · {price}`,
				if have >= item.price then "primary" else "secondary",
				2,
				function()
					request("Shop_Buy", { itemId = item.id })
				end
			).Parent =
				actions
		end
		if item.roundPrice then
			-- One each for everyone at the table.
			actionButton(
				`Round · {ChipRules.format(item.roundPrice)}`,
				if have >= item.roundPrice then "primary" else "secondary",
				3,
				function()
					request("Shop_Round", { itemId = item.id }, PanelHost.hide) -- out of the way to watch
				end
			).Parent =
				actions
		end
	end

	local tags = newTags(Style.text("BodyStrong", item.name, { LayoutOrder = 1 }), item.tier)
	local sipsLeft = Players.LocalPlayer:GetAttribute(SessionShop.SIPS_ATTRIBUTE)
	if item.kind == "sips" and owned and type(sipsLeft) == "number" then
		local label = Style.text(
			"Meta",
			if sipsLeft == 1 then "1 chug left" else `{sipsLeft} chugs left`,
			{ LayoutOrder = 4, TextColor3 = Theme.Color.GoldSoft }
		)
		label.Parent = tags
	end

	return card({
		id = item.id,
		order = order,
		worn = worn,
		picture = swatch(item),
		tags = tags,
		description = item.description,
		actions = actions,
	})
end

local KIND_TEXT = {
	border = "Glows around your picture while you talk.",
	frame = "The ring around your picture on your profile card.",
	title = "Shown with your name in every room.",
}

local function creditsRow(item: Cosmetics.Item, order: number, owned: boolean, worn: boolean): Frame
	local actions = newActions()
	if owned then
		actionButton(if worn then "Worn" else "Wear", if worn then "secondary" else "primary", 2, function()
			-- Pressing Worn takes it off: back to the default.
			local id = if worn then Cosmetics.DEFAULT[item.kind] else item.id
			request("Cosmetics_Equip", { kind = item.kind, id = id })
		end).Parent =
			actions
	else
		buyButton(item.id, item.credits or 0, balance("HR_Credits"), 2, function()
			request("Cosmetics_Buy", item.id)
		end).Parent =
			actions
	end
	local name = Style.text("BodyStrong", item.name, { LayoutOrder = 1 })
	if item.kind == "title" then
		CosmeticStyle.paint(name, item)
	end
	return card({
		id = item.id,
		order = order,
		worn = worn,
		picture = CosmeticPreview.new(item, 1),
		tags = newTags(name, item.tier or "Common"),
		description = KIND_TEXT[item.kind],
		actions = actions,
	})
end

local function renderChips(holder: Frame)
	local selected = tabs.chips:getSelected()
	local tab = SessionShop.TABS[1]
	for _, t in SessionShop.TABS do
		if t.id == selected then
			tab = t
		end
	end
	local owned = idSet("HR_ShopItems")
	local drink = Players.LocalPlayer:GetAttribute(SessionShop.DRINK_ATTRIBUTE)
	local order = 0
	for _, category in tab.categories do
		-- Tabs with several kinds (Flair) get a small heading per kind.
		if #tab.categories > 1 then
			for _, c in SessionShop.CATEGORIES do
				if c.id == category then
					order += 1
					Style.text("Label", string.upper(c.label), { LayoutOrder = order }).Parent = holder
				end
			end
		end
		local wornAttribute = SessionShop.ATTRIBUTE[category]
		local wornId = if wornAttribute then Players.LocalPlayer:GetAttribute(wornAttribute) else nil
		for _, item in SessionShop.inCategory(category) do
			order += 1
			local has = owned[item.id] == true or drink == item.id
			chipRow(item, order, has, wornId == item.id).Parent = holder
		end
	end
end

local function renderCredits(holder: Frame)
	local kind = tabs.credits:getSelected()
	local bought = CosmeticStyle.bought()
	local worn = CosmeticStyle.item(Players.LocalPlayer.UserId, kind).id
	for i, item in Cosmetics.forCredits(kind) do
		local owned = table.find(bought, item.id) ~= nil
		creditsRow(item, i, owned, worn == item.id).Parent = holder
	end
end

local ROBUX = utf8.char(0xE002) -- Roblox's own Robux sign
local passPrices: { [number]: number | false } = {} -- false = being looked up, or not for sale

-- The price comes from Roblox, so it is always the one set in the Creator Hub.
local function passPrice(pass: Passes.Pass): number?
	local known = passPrices[pass.passId]
	if known == nil then
		passPrices[pass.passId] = false
		task.spawn(function()
			local ok, info = pcall(function()
				return (MarketplaceService :: any):GetProductInfoAsync(pass.passId, Enum.InfoType.GamePass)
			end)
			if ok and type(info) == "table" and info.IsForSale and type(info.PriceInRobux) == "number" then
				passPrices[pass.passId] = info.PriceInRobux
				render()
			elseif not ok then
				passPrices[pass.passId] = nil -- asked again the next time the shop is drawn
			end
		end)
	end
	return known or nil
end

-- The passes shown: those on sale, and in Studio all of them.
local function shownPasses(): { Passes.Pass }
	local result = {}
	for _, pass in Passes.list do
		if pass.passId > 0 or RunService:IsStudio() then
			table.insert(result, pass)
		end
	end
	return result
end

local function passRow(pass: Passes.Pass, order: number): Frame
	local owned = Passes.owns(Players.LocalPlayer, pass.id)
	local actions = newActions()
	if owned then
		Chip.new({ text = "Owned", tone = "gold", layoutOrder = 1 }).Instance.Parent = actions
	elseif pass.passId == 0 then
		actionButton("Test it (Studio)", "secondary", 1, function()
			request("Pass_Test", pass.id)
		end).Parent =
			actions
	else
		local price = passPrice(pass)
		if price then
			actionButton(`{ROBUX} {ChipRules.format(price)}`, "primary", 1, function()
				MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, pass.passId)
			end).Parent =
				actions
		end
	end
	local picture = Create("Frame", {
		BackgroundColor3 = Theme.Color.CardRaised,
		Size = UDim2.fromOffset(48, 48),
		LayoutOrder = 1,
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.stroke(Theme.Color.Gold, 2),
			Style.art(pass.art, 38, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		},
	})
	return card({
		id = pass.id,
		order = order,
		worn = owned,
		picture = picture,
		tags = newTags(Style.text("BodyStrong", pass.name, { LayoutOrder = 1 })),
		description = pass.description,
		actions = actions,
	})
end

local function renderRobux(holder: Frame)
	local order = 0
	for _, pass in shownPasses() do
		order += 1
		passRow(pass, order).Parent = holder
		-- What the pass gives you to wear, with Wear buttons once you own it.
		if Passes.owns(Players.LocalPlayer, pass.id) then
			for _, item in SessionShop.ofPass(pass.id) do
				order += 1
				local worn = Players.LocalPlayer:GetAttribute(SessionShop.ATTRIBUTE[item.category]) == item.id
				chipRow(item, order, true, worn).Parent = holder
			end
		end
	end
end

render = function()
	local holder = list
	local p = panel
	if not holder or not shops or not p then
		return
	end
	local shop = shops:getSelected()
	for id, categoryTabs in tabs do
		categoryTabs.Instance.Visible = id == shop
	end
	for _, child in holder:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if shop == "robux" then
		p:setTitle("Shop", "Bought once with Robux, yours in every room. Looks and emotes only.")
		renderRobux(holder)
	elseif shop == "credits" then
		p:setTitle(
			"Shop",
			`You have {ChipRules.format(balance("HR_Credits"))} Credits, from the Daily Vault and finished games.`
		)
		renderCredits(holder)
	else
		p:setTitle(
			"Shop",
			`You have {ChipRules.format(balance("HR_Chips"))} chips. They're saved and follow you to every room.`
		)
		renderChips(holder)
	end
end

local function getPanel(): Panel.Panel
	if panel then
		return panel
	end
	local p = Panel.new({ title = "Shop", subtitle = "", art = "shop", width = WIDTH, maxHeight = 660 })
	local function changed()
		confirming = nil
		render()
	end
	local shopSpecs = {
		{ id = "chips", label = "Chip shop" },
		{ id = "credits", label = "Credits shop" },
	}
	if #shownPasses() > 0 then
		table.insert(shopSpecs, { id = "robux", label = "Robux shop" })
	end
	shops = Tabs.new(shopSpecs, "chips", 1)
	local specs = {}
	for _, tab in SessionShop.TABS do
		table.insert(specs, { id = tab.id, label = tab.label })
	end
	tabs.chips = Tabs.new(specs, SessionShop.TABS[1].id, 2)
	tabs.credits = Tabs.new({
		{ id = "border", label = "Speaking borders" },
		{ id = "frame", label = "Frames" },
		{ id = "title", label = "Titles" },
	}, "border", 2)
	for _, group in { shops, tabs.chips, tabs.credits } do
		group.Instance.Parent = p.Body
		group.Changed:Connect(changed)
	end
	list = Create("Frame", {
		Name = "Items",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Children = { Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Left) },
		Parent = p.Body,
	})
	panel = p
	local player = Players.LocalPlayer
	local watched = {
		"HR_Chips",
		"HR_ShopItems",
		"HR_Credits",
		Cosmetics.BOUGHT_ATTRIBUTE,
		SessionShop.DRINK_ATTRIBUTE,
		SessionShop.SIPS_ATTRIBUTE,
		SessionShop.USES_ATTRIBUTE,
	}
	for _, attribute in Cosmetics.ATTRIBUTE do
		table.insert(watched, attribute)
	end
	for _, pass in Passes.list do
		table.insert(watched, pass.attribute)
	end
	for _, attribute in SessionShop.ATTRIBUTE do
		table.insert(watched, attribute)
	end
	local function refresh()
		if PanelHost.current() == p then
			render()
		end
	end
	for _, attribute in watched do
		player:GetAttributeChangedSignal(attribute):Connect(refresh)
	end
	-- "Taken by" for one-per-room items.
	local folder = roomFolder()
	if folder then
		folder.AttributeChanged:Connect(function(name)
			if string.sub(name, 1, 6) == "Taken_" then
				refresh()
			end
		end)
	end
	return p
end

function ShopPanel.toggle()
	local p = getPanel()
	if PanelHost.current() == p then
		PanelHost.hide()
	else
		PanelHost.show(p)
		render()
	end
end

-- shop: "chips" | "credits" | "robux" (nil = whichever was open last).
function ShopPanel.open(shop: string?)
	local p = getPanel()
	if shop and shops then
		shops:select(shop)
	end
	PanelHost.show(p)
	render()
end

return ShopPanel
