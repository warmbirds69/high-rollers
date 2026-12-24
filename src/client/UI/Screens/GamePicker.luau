--!nonstrict
-- The gold "Play Game" button at the bottom centre, shown to the host and mods while no
-- game is running, and the panel it opens: every game's picture, one short instruction,
-- bots on or off and how many, and a Play button (Config/Games). Bots only get the seats
-- people left free, so the choice follows people sitting down and leaving.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Games = require(ReplicatedStorage.Shared.Config.Games)
local HostActions = require(ReplicatedStorage.Shared.Room.HostActions)
local Seating = require(ReplicatedStorage.Shared.Room.Seating)
local TableFill = require(ReplicatedStorage.Shared.Room.TableFill)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Button = require(script.Parent.Parent.Components.Button)
local Panel = require(script.Parent.Parent.Components.Panel)
local Toast = require(script.Parent.Parent.Components.Toast)
local Toggle = require(script.Parent.Parent.Components.Toggle)
local PanelHost = require(script.Parent.PanelHost)

local GamePicker = {}

local CARD_W = 292
local PICTURE_H = 176
local PHONE_PICTURE_H = 96 -- so the Play buttons show without scrolling
local TAP_H = 58 -- still a comfortable tap once the UI is scaled down for a phone
local ABOVE_SEATS = 8 -- gap between the button and the row of people at the table

local panel: Panel.Panel? = nil
local starting = false
local tableSeats = 9
local refreshBots: { () -> () } = {} -- one for each card

-- People at the table now; they all play.
local function peopleSeated(): number
	local count = 0
	for _, other in Players:GetPlayers() do
		local spot = Seating.decode(tostring(other:GetAttribute("HR_Spot") or ""))
		if spot and spot.kind == "table" then
			count += 1
		end
	end
	return count
end

local function play(id: string, bots: number, button)
	if starting then
		return
	end
	starting = true
	button:setLoading(true)
	local ok, result = pcall(NetClient.invoke, "Game_Start", id, bots)
	starting = false
	button:setLoading(false)
	if ok and type(result) == "table" and result.ok then
		PanelHost.hide()
		return
	end
	Toast.show(
		if ok
				and type(result) == "table"
				and result.message
			then result.message
			else "Couldn't start the game. Try again in a moment.",
		"error",
		4
	)
end

-- The "Bots" line of a card: a switch and, when on, how many. Returns it with a function
-- that gives the number to start with.
local function botsLine(entry: Games.Game, order: number, button): (Frame, () -> number)
	local limits = { seats = tableSeats, min = entry.min, max = entry.max }
	local on, wanted = true, entry.bots
	local function bots(): number
		return if on then TableFill.bots(peopleSeated(), wanted, limits) else 0
	end

	local toggle = Toggle.new(true, 2)
	local number = Style.text("Heading", "", {
		LayoutOrder = 2,
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.fromOffset(26, 40),
		TextXAlignment = Enum.TextXAlignment.Center,
		Children = { Chunky.ink(nil, 2) },
	})
	local function refresh()
		local people = peopleSeated()
		local _, most = TableFill.range(people, limits)
		local count = bots()
		toggle:set(on and most > 0)
		toggle:setDisabled(most == 0)
		number.Text = tostring(count)
		number.TextTransparency = if count == 0 then 0.5 else 0
		local problem = TableFill.problem(entry.name, people, count, limits)
		button:setDisabled(problem ~= nil)
		button:setText(
			if not problem
				then "Play"
				elseif people == 0 then "Sit at the table first"
				else `Needs {entry.min} players`
		)
	end
	local function step(text: string, stepOrder: number, delta: number)
		local b = Button.new({ text = text, layoutOrder = stepOrder, width = UDim.new(0, 40) })
		b.Instance.Name = if delta > 0 then "More" else "Fewer"
		b.Instance.Size = UDim2.fromOffset(40, 40)
		b.Activated:Connect(function()
			local _, most = TableFill.range(peopleSeated(), limits)
			local count = math.clamp(bots() + delta, 0, most)
			on = count > 0
			if on then
				wanted = count
			end
			refresh()
		end)
		return b.Instance
	end
	toggle.Changed:Connect(function(value)
		on = value
		refresh()
	end)
	table.insert(refreshBots, refresh)
	refresh()

	local line = Create("Frame", {
		Name = "Bots",
		LayoutOrder = order,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		Children = {
			Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(0.5, 1),
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						10,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
					Style.text("Button", "Bots", { LayoutOrder = 1, Children = { Chunky.ink(nil) } }),
					toggle.Instance,
				},
			}),
			Create("Frame", {
				Name = "Count",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromScale(0.5, 1),
				Children = {
					Style.list(
						Enum.FillDirection.Horizontal,
						8,
						Enum.HorizontalAlignment.Right,
						Enum.VerticalAlignment.Center
					),
					step("–", 1, -1),
					number,
					step("+", 3, 1),
				},
			}),
		},
	})
	return line, bots
end

local function card(entry: Games.Game, order: number): Frame
	local button = Button.new({ text = "Play", variant = "primary", layoutOrder = 5, width = UDim.new(1, 0) })
	button.Instance.Size = UDim2.new(1, 0, 0, TAP_H)
	local line, bots = botsLine(entry, 4, button)
	button.Activated:Connect(function()
		play(entry.id, bots(), button)
	end)
	local picture = Create("ImageButton", {
		Name = "Picture",
		AutoButtonColor = false,
		LayoutOrder = 1,
		Size = UDim2.new(1, 0, 0, if Viewport.isPhone() then PHONE_PICTURE_H else PICTURE_H),
		BackgroundColor3 = Theme.Color.PurpleDeep,
		Image = if entry.picture ~= 0 then `rbxassetid://{entry.picture}` else "",
		ScaleType = Enum.ScaleType.Crop,
		Children = {
			Style.corner(Theme.Radius.Card),
			if entry.picture == 0
				then Style.art(entry.art, 96, {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
				})
				else nil,
		},
	})
	picture.Activated:Connect(function()
		play(entry.id, bots(), button)
	end)
	return Create("Frame", {
		Name = entry.id,
		LayoutOrder = order,
		BackgroundColor3 = Theme.Color.Card,
		Size = UDim2.fromOffset(CARD_W, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.rim(),
			Style.padding(10),
			Style.list(Enum.FillDirection.Vertical, 8),
			picture,
			Style.text("Heading", entry.name, { LayoutOrder = 2, Children = { Chunky.ink(nil, 2) } }),
			Style.text("Body", entry.how, {
				LayoutOrder = 3,
				Size = UDim2.new(1, 0, 0, 38),
				AutomaticSize = Enum.AutomaticSize.None,
				TextWrapped = true,
				TextYAlignment = Enum.TextYAlignment.Top,
				TextColor3 = Theme.Color.Text,
			}),
			line,
			button.Instance,
		},
	})
end

local function getPanel(): Panel.Panel
	if panel then
		return panel
	end
	local made = Panel.new({
		title = "Pick a game",
		width = #Games.list * (CARD_W + Theme.Space.M) - Theme.Space.M + Theme.Space.L * 2,
	})
	local row = Create("Frame", {
		Name = "Games",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Children = { Style.list(Enum.FillDirection.Horizontal, Theme.Space.M) },
		Parent = made.Body,
	})
	for i, entry in Games.list do
		card(entry, i).Parent = row
	end
	panel = made
	return made
end

function GamePicker.start(folder: Instance, seats: number)
	tableSeats = seats
	local main = Layers.get().Main
	local player = Players.LocalPlayer
	local button =
		Button.new({ text = "Play Game", variant = "primary", size = "large", width = UDim.new(0, 210) })
	button.Instance.Size = UDim2.fromScale(1, 1)
	-- The button has a UIScale of its own (for presses), so the layer's goes on a holder.
	local instance: Frame = Create("Frame", {
		Name = "PlayGame",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(220, TAP_H),
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
		Children = { button.Instance },
		Parent = main,
	})
	Layers.applyScale(instance)
	button.Activated:Connect(function()
		PanelHost.show(getPanel())
	end)

	local seatRow = main:WaitForChild("SeatRow", 10) :: Frame?
	local function place()
		-- Dead centre and as low as it goes: just above the people at the table (their row is centred too).
		local seats = if seatRow then seatRow.AbsoluteSize.Y else 0
		local base = if seatRow then -seatRow.Position.Y.Offset else 0
		local lift = if seats > 0 then base + seats + ABOVE_SEATS else 0
		instance.Position = UDim2.new(0.5, 0, 1, -math.max(lift, Theme.Space.L))
	end
	place()
	if seatRow then
		seatRow:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
		seatRow:GetPropertyChangedSignal("Position"):Connect(place)
	end

	local function refresh()
		local hostId = folder:GetAttribute("HostUserId")
		local someoneInCharge = false
		for _, other in Players:GetPlayers() do
			if other.UserId == hostId or other:GetAttribute("HR_Mod") == true then
				someoneInCharge = true
			end
		end
		local running = (folder:GetAttribute("Game") or "") ~= ""
		local allowed = HostActions.canPickGame(
			player.UserId == hostId,
			player:GetAttribute("HR_Mod") == true,
			someoneInCharge
		)
		instance.Visible = allowed and not running
		if panel and PanelHost.current() == panel and not instance.Visible then
			PanelHost.hide() -- someone else just started one
		end
	end
	folder:GetAttributeChangedSignal("Game"):Connect(refresh)
	folder:GetAttributeChangedSignal("HostUserId"):Connect(refresh)
	local function seatsChanged()
		for _, update in refreshBots do
			update()
		end
	end
	local function watch(other: Player)
		other:GetAttributeChangedSignal("HR_Spot"):Connect(seatsChanged)
		other:GetAttributeChangedSignal("HR_Mod"):Connect(refresh)
	end
	for _, other in Players:GetPlayers() do
		watch(other)
	end
	Players.PlayerAdded:Connect(function(other)
		watch(other)
		refresh()
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
		task.defer(seatsChanged)
	end)
	refresh()
end

return GamePicker
