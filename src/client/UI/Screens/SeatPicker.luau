--!nonstrict
-- "Pick a seat" panel (the reference's Move player screen).
--   * For yourself: any free table seat (the host seat only for the host) or the
--     audience. Sent as Seat_Request; the server decides.
--   * For the host moving someone else: free table seats (never the host seat) or
--     the audience. Sent as Host_Action; the server checks the host again.
-- Seats update live while the panel is open.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Interact = require(script.Parent.Parent.Core.Interact)
local Motion = require(script.Parent.Parent.Core.Motion)
local Panel = require(script.Parent.Parent.Components.Panel)
local Button = require(script.Parent.Parent.Components.Button)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Toast = require(script.Parent.Parent.Components.Toast)
local PanelHost = require(script.Parent.PanelHost)
local RoomContext = require(script.Parent.Parent.Parent.Controllers.RoomContext)

local SeatPicker = {}

local WIDTH = 460
local CELL_H = 60

local panel: Panel.Panel? = nil
local cleanup: { RBXScriptConnection } = {}
local busy = false

-- Optional: what to reopen when the picker's back arrow is pressed.
SeatPicker.backTo = nil :: Panel.Panel?

local function clear()
	for _, conn in cleanup do
		conn:Disconnect()
	end
	table.clear(cleanup)
end

local function getPanel(): Panel.Panel
	if panel then
		return panel
	end
	local p = Panel.new({
		title = "Change seat",
		art = "seat",
		subtitle = "Pick a seat",
		width = WIDTH,
		maxHeight = 620,
		showBack = true,
	})
	p.Back:Connect(function()
		if SeatPicker.backTo then
			PanelHost.show(SeatPicker.backTo)
		else
			PanelHost.hide()
		end
	end)
	PanelHost.Changed:Connect(function(open)
		if open ~= p then
			clear()
		end
	end)
	panel = p
	return p
end

local function displayName(userId: number): string
	local player = Players:GetPlayerByUserId(userId)
	return if player then player.DisplayName else "Someone"
end

local function seatCell(props: {
	order: number,
	title: string,
	detail: string,
	occupant: number,
	enabled: boolean,
	current: boolean,
	onPick: () -> (),
}): TextButton
	local stroke = Style.stroke(if props.current then Theme.Color.Gold else Theme.Color.Line)
	local icon = if props.occupant ~= 0
		then Avatar.new({ userId = props.occupant, size = 36, layoutOrder = 1 }).Instance
		else Style.icon("armchair", 24, Theme.Color.TextMuted, { LayoutOrder = 1 })
	local cell: TextButton = Create("TextButton", {
		Name = props.title,
		Text = "",
		AutoButtonColor = false,
		LayoutOrder = props.order,
		BackgroundColor3 = Theme.Color.Card,
		Active = props.enabled,
		Children = {
			Style.corner(Theme.Radius.Card),
			stroke,
			Style.padding(0, 12, 0, 12),
			Style.list(
				Enum.FillDirection.Horizontal,
				10,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			icon,
			Create("Frame", {
				Name = "Text",
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(0, 0),
				AutomaticSize = Enum.AutomaticSize.XY,
				LayoutOrder = 2,
				Children = {
					Style.list(Enum.FillDirection.Vertical, 0, Enum.HorizontalAlignment.Left),
					Style.text("BodyStrong", props.title, {
						LayoutOrder = 1,
						TextColor3 = if props.enabled or props.current
							then Theme.Color.Text
							else Theme.Color.TextMuted,
					}),
					Style.text("Meta", props.detail, { LayoutOrder = 2 }),
				},
			}),
		},
	})
	if props.enabled then
		Interact.attach(cell, {
			hover = function(v)
				Motion.play(
					cell,
					"Hover",
					{ BackgroundColor3 = if v then Theme.Color.CardHover else Theme.Color.Card }
				)
			end,
		})
		cell.Activated:Connect(props.onPick)
	end
	return cell
end

-- Opens the picker for a player (yourself, or someone else if you're the host).
function SeatPicker.open(userId: number)
	local context = RoomContext.get()
	if not context then
		return
	end
	local p = getPanel()
	clear()
	local me = Players.LocalPlayer
	local isSelf = userId == me.UserId
	local amHost = RoomContext.hostUserId() == me.UserId
	-- Choosing seats is a host tool.
	if not amHost then
		return
	end
	local target = Players:GetPlayerByUserId(userId)
	if not target then
		Toast.show("That player isn't in the room any more.", "error", 3)
		return
	end
	p:setTitle(if isSelf then "Change seat" else `Move {target.DisplayName}`, "Pick a seat")

	local body = p.Body
	for _, child in body:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	-- Who is being moved
	Create("Frame", {
		Name = "Who",
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.new(1, 0, 0, 56),
		LayoutOrder = 1,
		Children = {
			Style.corner(Theme.Radius.Card),
			Style.padding(0, 12, 0, 12),
			Style.list(
				Enum.FillDirection.Horizontal,
				10,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Avatar.new({ userId = userId, size = 36, layoutOrder = 1 }).Instance,
			Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(0, 0),
				AutomaticSize = Enum.AutomaticSize.XY,
				LayoutOrder = 2,
				Children = {
					Style.list(Enum.FillDirection.Vertical, 0, Enum.HorizontalAlignment.Left),
					Style.text("BodyStrong", target.DisplayName, { LayoutOrder = 1 }),
					Style.text("Meta", `@{target.Name}`, { LayoutOrder = 2 }),
				},
			}),
		},
		Parent = body,
	})

	local grid: Frame = Create("Frame", {
		Name = "Seats",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		LayoutOrder = 3,
		Children = {
			Create("UIGridLayout", {
				CellSize = UDim2.new(0.5, -5, 0, CELL_H),
				CellPadding = UDim2.fromOffset(10, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = body,
	})
	local audienceHolder: Frame = Create("Frame", {
		Name = "AudienceHolder",
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, CELL_H),
		LayoutOrder = 4,
		Parent = body,
	})

	-- index nil with "table" = any open seat (Quick seat).
	local function pick(kind: Seating.Kind, index: number?)
		if busy then
			return
		end
		if isSelf then
			NetClient.fire(
				"Seat_Request",
				{ kind = kind, index = index, quick = kind == "table" and index == nil }
			)
			PanelHost.hide()
			return
		end
		busy = true
		task.spawn(function()
			local action = if kind == "audience" then "toAudience" else "moveSeat"
			local ok, result =
				pcall(NetClient.invoke, "Host_Action", { action = action, userId = userId, seat = index })
			busy = false
			if ok and type(result) == "table" and result.ok then
				PanelHost.hide()
			else
				local message = if ok
						and type(result) == "table"
						and type(result.message) == "string"
					then result.message
					else "That didn't work. Try again in a moment."
				Toast.show(message, "error", 3)
			end
		end)
	end

	local quick = Button.new({
		text = "Quick seat",
		variant = "primary",
		art = "seat",
		width = UDim.new(1, 0),
		layoutOrder = 2,
	})
	quick.Activated:Connect(function()
		pick("table", nil)
	end)
	quick.Instance.Parent = body
	local unseat = Button.new({
		text = "Unseat",
		variant = "danger",
		art = "players",
		width = UDim.new(1, 0),
		layoutOrder = 2,
	})
	unseat.Activated:Connect(function()
		pick("audience", nil)
	end)
	unseat.Instance.Parent = body

	local function render()
		for _, child in grid:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for _, child in audienceHolder:GetChildren() do
			child:Destroy()
		end
		local spot = Seating.decode(tostring(target:GetAttribute("HR_Spot") or ""))
		local atTable = spot ~= nil and spot.kind == "table"
		quick.Instance.Visible = not atTable
		unseat.Instance.Visible = atTable
		local targetIsHost = userId == RoomContext.hostUserId()
		for index, seat in context.tableSeats do
			local occupant = RoomContext.occupant(seat)
			local isCurrent = spot ~= nil and spot.kind == "table" and spot.index == index
			local isHostSeat = index == context.hostSeat
			local detail = if isCurrent
				then "Current seat"
				elseif occupant ~= 0 then displayName(occupant)
				elseif isHostSeat then "Host seat"
				else "Empty"
			local enabled = not isCurrent and occupant == 0 and (not isHostSeat or targetIsHost)
			seatCell({
				order = index,
				title = if isHostSeat then `Seat {index}  ·  Host` else `Seat {index}`,
				detail = detail,
				occupant = occupant,
				enabled = enabled,
				current = isCurrent,
				onPick = function()
					pick("table", index)
				end,
			}).Parent =
				grid
		end

		local watching = 0
		for _, seat in context.audienceSpots do
			if RoomContext.occupant(seat) ~= 0 then
				watching += 1
			end
		end
		local inAudience = spot ~= nil and spot.kind == "audience"
		local full = watching >= #context.audienceSpots
		local cell = seatCell({
			order = 1,
			title = "Audience",
			detail = if inAudience
				then "Watching now"
				elseif full then "Full"
				else `{watching}/{#context.audienceSpots} watching`,
			occupant = 0,
			enabled = not inAudience and not full,
			current = inAudience,
			onPick = function()
				pick("audience", nil)
			end,
		})
		cell.Size = UDim2.fromScale(1, 1)
		cell.Parent = audienceHolder
	end

	local scheduled = false
	local function schedule()
		if not scheduled then
			scheduled = true
			task.defer(function()
				scheduled = false
				if PanelHost.current() == p then
					render()
				end
			end)
		end
	end
	for _, seat in context.tableSeats do
		table.insert(cleanup, seat:GetAttributeChangedSignal("HR_OccupantUserId"):Connect(schedule))
	end
	for _, seat in context.audienceSpots do
		table.insert(cleanup, seat:GetAttributeChangedSignal("HR_OccupantUserId"):Connect(schedule))
	end
	table.insert(cleanup, target:GetAttributeChangedSignal("HR_Spot"):Connect(schedule))
	render()

	local cancel =
		Button.new({ text = "Cancel", variant = "secondary", width = UDim.new(1, 0), layoutOrder = 5 })
	cancel.Activated:Connect(function()
		PanelHost.hide()
	end)
	cancel.Instance.Parent = body

	PanelHost.show(p)
end

return SeatPicker
