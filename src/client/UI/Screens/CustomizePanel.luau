--!nonstrict
-- "Customize" panel: pick your speaking border, profile frame and title
-- (Config/Cosmetics). Opened from your own profile card. Everything is earned from your
-- profile stats; locked items show what unlocks them and how far along you are.
-- Equipping is a server request (Cosmetics_Equip); the server checks the unlock again.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local CosmeticStyle = require(script.Parent.Parent.Core.CosmeticStyle)
local Panel = require(script.Parent.Parent.Components.Panel)
local Tabs = require(script.Parent.Parent.Components.Tabs)
local Button = require(script.Parent.Parent.Components.Button)
local Skeleton = require(script.Parent.Parent.Components.Skeleton)
local Toast = require(script.Parent.Parent.Components.Toast)
local PanelHost = require(script.Parent.PanelHost)

local CustomizePanel = {}

local WIDTH = 500
local ROW_H = 68
local PREVIEW = 44

local TAB_KIND: { [string]: Cosmetics.Kind } = {
	borders = "border",
	frames = "frame",
	titles = "title",
}

local panel: Panel.Panel? = nil
local tabs = nil
local list: Frame? = nil
local stats: Cosmetics.Stats? = nil
local busy = false
local render: () -> ()

local function headshot(): string
	return `rbxthumb://type=AvatarHeadShot&id={Players.LocalPlayer.UserId}&w=150&h=150`
end

-- A small picture of what the item looks like on you.
local function preview(item: Cosmetics.Item): GuiObject
	if item.kind == "title" then
		local color = if item.colors[1] then Color3.fromHex(item.colors[1]) else Theme.Color.TextMuted
		local holder = Create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(PREVIEW, PREVIEW),
			LayoutOrder = 1,
			Children = {
				Style.icon(if item.colors[1] then "star" else "x", 22, color, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				}),
			},
		})
		return holder
	end
	local image = Create("ImageLabel", {
		BackgroundColor3 = Theme.Color.CardRaised,
		Image = headshot(),
		Size = UDim2.fromScale(1, 1),
		ZIndex = 2,
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	local holder = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(PREVIEW, PREVIEW),
		LayoutOrder = 1,
		Children = { image },
	})
	if item.kind == "border" then
		-- The halo as it looks while you talk.
		local glow = Create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, 10, 1, 10),
			BackgroundTransparency = 0.25,
			ZIndex = 1,
			Children = { Style.corner(Theme.Radius.Pill) },
			Parent = holder,
		})
		CosmeticStyle.paint(glow, item)
	else
		local ring = Style.stroke(Theme.Color.Line, 3)
		ring.Parent = image
		CosmeticStyle.paint(ring, item)
	end
	return holder
end

local function equip(item: Cosmetics.Item)
	if busy then
		return
	end
	busy = true
	task.spawn(function()
		local ok, result = pcall(NetClient.invoke, "Cosmetics_Equip", { kind = item.kind, id = item.id })
		busy = false
		if ok and type(result) == "table" and result.ok then
			Toast.show(`{item.name} equipped`, "success", 2)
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

local function row(item: Cosmetics.Item, order: number, equipped: boolean): Frame
	local unlocked = stats ~= nil and Cosmetics.isUnlocked(item, stats :: Cosmetics.Stats)
	local nameLabel = Style.text("BodyStrong", item.name, {
		LayoutOrder = 1,
		TextColor3 = if unlocked then Theme.Color.Text else Theme.Color.TextMuted,
	})
	if item.kind == "title" and unlocked and item.colors[1] then
		CosmeticStyle.paint(nameLabel, item)
	end
	local detail = Cosmetics.requirement(item)
	if not unlocked and stats then
		local progress = Cosmetics.progressText(item, stats :: Cosmetics.Stats)
		if progress ~= "" then
			detail = `{detail}  ·  {progress}`
		end
	end

	local right: GuiObject
	if equipped then
		right = Create("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(110, 32),
			Children = {
				Style.list(
					Enum.FillDirection.Horizontal,
					6,
					Enum.HorizontalAlignment.Right,
					Enum.VerticalAlignment.Center
				),
				Style.icon("check", 16, Theme.Color.Gold, { LayoutOrder = 1 }),
				Style.text("BodyStrong", "Equipped", { LayoutOrder = 2, TextColor3 = Theme.Color.Gold }),
			},
		})
	elseif unlocked then
		local button = Button.new({ text = "Equip", variant = "secondary", width = UDim.new(0, 96) })
		button.Activated:Connect(function()
			equip(item)
		end)
		right = button.Instance
	else
		right = Style.icon("lock", 18, Theme.Color.TextMuted)
	end
	right.AnchorPoint = Vector2.new(1, 0.5)
	right.Position = UDim2.new(1, -12, 0.5, 0)

	return Create("Frame", {
		Name = item.id,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, ROW_H),
		LayoutOrder = order,
		Children = {
			Style.corner(Theme.Radius.Card),
			Style.stroke(if equipped then Theme.Color.Gold else Theme.Color.Line),
			Create("Frame", {
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(14, 0),
				Size = UDim2.new(1, -140, 1, 0),
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						12,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					preview(item),
					Create("Frame", {
						BackgroundTransparency = 1,
						Size = UDim2.new(1, -PREVIEW - 12, 0, 0),
						AutomaticSize = Enum.AutomaticSize.Y,
						LayoutOrder = 2,
						Children = {
							Style.list(Enum.FillDirection.Vertical, 2, Enum.HorizontalAlignment.Left),
							nameLabel,
							Style.text("Meta", detail, {
								LayoutOrder = 2,
								AutomaticSize = Enum.AutomaticSize.None,
								Size = UDim2.new(1, 0, 0, 16),
								TextTruncate = Enum.TextTruncate.AtEnd,
							}),
						},
					}),
				},
			}),
			right,
		},
	})
end

render = function()
	local holder = list
	if not holder or not tabs then
		return
	end
	for _, child in holder:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	if not stats then
		for i = 1, 4 do
			local s = Skeleton.new(UDim2.new(1, 0, 0, ROW_H), Theme.Radius.Card, i)
			s.Parent = holder
		end
		return
	end
	local kind = TAB_KIND[tabs:getSelected()]
	local equippedId = CosmeticStyle.item(Players.LocalPlayer.UserId, kind).id
	for i, item in Cosmetics.list(kind) do
		row(item, i, item.id == equippedId).Parent = holder
	end
end

local function loadStats()
	stats = nil
	render()
	task.spawn(function()
		local ok, result = pcall(NetClient.invoke, "Profile_Get", Players.LocalPlayer.UserId)
		if ok and type(result) == "table" and result.ok and type(result.profile) == "table" then
			stats = result.profile
			render()
		else
			local message = if ok
					and type(result) == "table"
					and type(result.message) == "string"
				then result.message
				else "Couldn't load your profile. Try again in a moment."
			Toast.show(message, "error", 4)
			PanelHost.hide()
		end
	end)
end

local function getPanel(): Panel.Panel
	if panel then
		return panel
	end
	local p = Panel.new({
		title = "Customize",
		art = "star",
		subtitle = "Earned by playing. Everyone in the room sees your look.",
		width = WIDTH,
		maxHeight = 640,
	})
	tabs = Tabs.new({
		{ id = "borders", label = "Speaking borders" },
		{ id = "frames", label = "Profile frames" },
		{ id = "titles", label = "Titles" },
	}, "borders", 1)
	tabs.Instance.Parent = p.Body
	tabs.Changed:Connect(function()
		render()
	end)
	list = Create("Frame", {
		Name = "Items",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 2,
		Children = {
			Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Left),
		},
		Parent = p.Body,
	})
	-- Redraw when the server confirms a change (also from another device or server).
	local player = Players.LocalPlayer
	for _, kind in Cosmetics.KINDS do
		player:GetAttributeChangedSignal(Cosmetics.ATTRIBUTE[kind]):Connect(function()
			if PanelHost.current() == p then
				render()
			end
		end)
	end
	panel = p
	return p
end

function CustomizePanel.open()
	local p = getPanel()
	PanelHost.show(p)
	loadStats()
end

return CustomizePanel
