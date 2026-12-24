--!nonstrict
-- The chip shop (Config/SessionShop), opened from the room's left rail or the chip pill
-- in the room header. Tabs per category; each item shows its tier, price and state:
--   Buy (session) · Keep (keepsake, saved for good, asks to confirm) · Wear / Worn
--   Round (drinks: one for everyone at the table) · Buy 5 (emote packs, played from the left rail: ReactionRail)
-- Every purchase is a server request (Shop_Buy / Shop_Equip); the server checks it.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local SessionShop = require(ReplicatedStorage.Shared.Config.SessionShop)
local ChipRules = require(ReplicatedStorage.Shared.Room.ChipRules)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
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
	entrance = "leave",
	reaction_applause = "hand",
	reaction_hearts = "smile",
	reaction_sick = "sick",
}

local panel: Panel.Panel? = nil
local tabs = nil
local list: Frame? = nil
local busy = false
local confirmKeep: string? = nil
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

local function balance(): number
	local value = Players.LocalPlayer:GetAttribute("HR_Chips")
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

local function row(item, order: number, owned, kept, worn): Frame
	local actions = Create("Frame", {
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
	local isWorn = SessionShop.isWorn(item.category)
	local have = balance()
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
				request("Shop_Buy", { itemId = item.id, keepsake = false }, function()
					Toast.show(`{item.name} added to the buttons on the left`, "success", 3)
				end)
			end
		).Parent =
			actions
	else
		if owned or kept then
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
		elseif takenBy(item) and not owned then
			Chip.new({ text = `Taken by {takenBy(item)}`, tone = "neutral", layoutOrder = 2 }).Instance.Parent =
				actions
		else
			actionButton(
				`Buy · {price}`,
				if have >= item.price then "primary" else "secondary",
				2,
				function()
					request("Shop_Buy", { itemId = item.id, keepsake = false })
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
		if item.keepsakePrice and not kept and not owned then
			local keepPrice = ChipRules.format(item.keepsakePrice)
			local confirming = confirmKeep == item.id
			actionButton(
				if confirming then `Confirm · {keepPrice}` else `Keep · {keepPrice}`,
				if confirming then "primary" else "ghost",
				3,
				function()
					if confirmKeep ~= item.id then
						confirmKeep = item.id
						render()
						task.delay(4, function()
							if confirmKeep == item.id then
								confirmKeep = nil
								render()
							end
						end)
						return
					end
					confirmKeep = nil
					request("Shop_Buy", { itemId = item.id, keepsake = true }, function()
						Toast.show(`{item.name} is yours to keep in every server`, "success", 3)
					end)
				end
			).Parent =
				actions
		end
	end

	local tags = Create("Frame", {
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
			Style.text("BodyStrong", item.name, { LayoutOrder = 1 }),
			Chip.new({ text = item.tier, tone = TIER_TONE[item.tier] or "neutral", layoutOrder = 2 }).Instance,
			if kept then Chip.new({ text = "Kept", tone = "gold", layoutOrder = 3 }).Instance else nil,
		},
	})
	local sipsLeft = Players.LocalPlayer:GetAttribute(SessionShop.SIPS_ATTRIBUTE)
	if item.kind == "sips" and owned and type(sipsLeft) == "number" then
		local label = Style.text(
			"Meta",
			if sipsLeft == 1 then "1 chug left" else `{sipsLeft} chugs left`,
			{ LayoutOrder = 4, TextColor3 = Theme.Color.GoldSoft }
		)
		label.Parent = tags
	end

	return Create("Frame", {
		Name = item.id,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, ROW_H),
		LayoutOrder = order,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(2),
			Chunky.rim(if worn then Theme.Color.Gold else nil),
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
					swatch(item),
					Create("Frame", {
						BackgroundTransparency = 1,
						Size = UDim2.new(1, -60, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						LayoutOrder = 2,
						Children = {
							Style.list(Enum.FillDirection.Vertical, 4, Enum.HorizontalAlignment.Left),
							tags,
							Style.text("Meta", item.description, {
								LayoutOrder = 2,
								AutomaticSize = Enum.AutomaticSize.Y,
								Size = UDim2.new(1, 0, 0, 0),
								TextWrapped = true,
							}),
						},
					}),
				},
			}),
			actions,
		},
	})
end

render = function()
	local holder = list
	local p = panel
	if not holder or not tabs or not p then
		return
	end
	p:setTitle(
		"Chip shop",
		`You have {ChipRules.format(balance())} chips. Chips reset when you leave; Keepsakes stay with you.`
	)
	for _, child in holder:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local selected = tabs:getSelected()
	local tab = SessionShop.TABS[1]
	for _, t in SessionShop.TABS do
		if t.id == selected then
			tab = t
		end
	end
	local owned = idSet("HR_ShopOwned")
	local kept = idSet("HR_Keepsakes")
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
			row(item, order, owned[item.id] == true, kept[item.id] == true, wornId == item.id).Parent = holder
		end
	end
end

local function getPanel(): Panel.Panel
	if panel then
		return panel
	end
	local p = Panel.new({ title = "Chip shop", subtitle = "", art = "shop", width = WIDTH, maxHeight = 660 })
	local specs = {}
	for _, tab in SessionShop.TABS do
		table.insert(specs, { id = tab.id, label = tab.label })
	end
	tabs = Tabs.new(specs, SessionShop.TABS[1].id, 1)
	tabs.Instance.Parent = p.Body
	tabs.Changed:Connect(function()
		confirmKeep = nil
		render()
	end)
	list = Create("Frame", {
		Name = "Items",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Children = { Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Left) },
		Parent = p.Body,
	})
	panel = p
	local player = Players.LocalPlayer
	local watched =
		{ "HR_Chips", "HR_ShopOwned", "HR_Keepsakes", SessionShop.SIPS_ATTRIBUTE, SessionShop.USES_ATTRIBUTE }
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

function ShopPanel.open()
	local p = getPanel()
	PanelHost.show(p)
	render()
end

return ShopPanel
