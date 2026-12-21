--!nonstrict
-- The Lounge LED wall: a SurfaceGui on Lounge.Screen showing
--   left   a leaderboard that cycles through Config/Leaderboards every BOARD_CYCLE seconds
--   right  the live server list, busiest first, each with a Join button
--   bottom a ticker that scrolls the leaders and the live rooms
-- Data comes from ReplicatedStorage.HR_Lounge (LoungeScreenService). Nothing on the wall
-- is made up: an empty board or list says so.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Activities = require(ReplicatedStorage.Shared.Config.Activities)
local Leaderboards = require(ReplicatedStorage.Shared.Config.Leaderboards)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.Core.Create)
local Motion = require(script.Parent.Parent.Core.Motion)
local Toast = require(script.Parent.Parent.Components.Toast)

local LoungeScreen = {}

local BOARD_CYCLE = 10
local BOARD_ROWS = 8
local ROOM_ROWS = 7
local TICKER_SPEED = 140 -- pixels per second on the wall

local F = Theme.Font
local Color = Theme.Color

local function label(props)
	local base = {
		BackgroundTransparency = 1,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Center,
		TextColor3 = Color.Text,
		FontFace = F.Body,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}
	for k, v in props do
		base[k] = v
	end
	return Create("TextLabel", base)
end

local function corner(r)
	return Create("UICorner", { CornerRadius = UDim.new(0, r) })
end

local function decode(text: any, fallback)
	if type(text) ~= "string" or text == "" then
		return fallback
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, text)
	return if ok and type(value) == "table" then value else fallback
end

function LoungeScreen.start(screenPart: BasePart, data: Folder)
	local player = Players.LocalPlayer
	local pixelsPerStud = screenPart:GetAttribute("HR_PixelsPerStud") or 50
	local W = math.floor(screenPart.Size.X * pixelsPerStud)
	local H = math.floor(screenPart.Size.Y * pixelsPerStud)
	local PAD = 44

	local gui = Create("SurfaceGui", {
		Name = "HR_LoungeScreen",
		Adornee = screenPart,
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = pixelsPerStud,
		LightInfluence = 0,
		Brightness = 1.3,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ClipsDescendants = true,
	})

	local canvas = Create("Frame", {
		Name = "Canvas",
		BackgroundColor3 = Color.Base,
		Size = UDim2.fromScale(1, 1),
		Children = {
			Create("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(Color3.fromRGB(18, 16, 24), Color3.fromRGB(6, 6, 8)),
			}),
		},
		Parent = gui,
	})
	local inner = Create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(PAD, PAD - 8),
		Size = UDim2.fromOffset(W - PAD * 2, H - PAD * 2 + 8),
		Parent = canvas,
	})
	local innerW = W - PAD * 2
	local innerH = H - PAD * 2 + 8

	---------------------------------------------------------------- header
	label({
		Text = "HIGH ROLLERS",
		FontFace = F.Title,
		TextSize = 76,
		TextColor3 = Color.Gold,
		Size = UDim2.fromOffset(900, 90),
		Parent = inner,
	})
	local liveDot = Create("Frame", {
		BackgroundColor3 = Color.Success,
		Size = UDim2.fromOffset(20, 20),
		AnchorPoint = Vector2.new(1, 0.5),
		Children = { corner(10) },
		Parent = inner,
	})
	local liveText = label({
		Text = "",
		FontFace = F.Heading,
		TextSize = 34,
		TextColor3 = Color.Text,
		TextXAlignment = Enum.TextXAlignment.Right,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromOffset(innerW, 0),
		Size = UDim2.fromOffset(900, 90),
		Parent = inner,
	})
	Create("Frame", {
		BackgroundColor3 = Color.Gold,
		BorderSizePixel = 0,
		Position = UDim2.fromOffset(0, 100),
		Size = UDim2.fromOffset(innerW, 3),
		Parent = inner,
	})

	local BODY_Y = 128
	local TICKER_H = 96
	local BODY_H = innerH - BODY_Y - TICKER_H - 24
	local LEFT_W = 860
	local GAP = 40

	local function card(x, w)
		return Create("Frame", {
			BackgroundColor3 = Color.Panel,
			Position = UDim2.fromOffset(x, BODY_Y),
			Size = UDim2.fromOffset(w, BODY_H),
			Children = {
				corner(22),
				Create("UIStroke", { Color = Color.Line, Thickness = 2 }),
			},
			Parent = inner,
		})
	end

	---------------------------------------------------------------- leaderboard
	local boardCard = card(0, LEFT_W)
	local boardTitle = label({
		Text = "",
		FontFace = F.Title,
		TextSize = 42,
		Position = UDim2.fromOffset(32, 18),
		Size = UDim2.fromOffset(LEFT_W - 160, 56),
		Parent = boardCard,
	})
	local boardPage = label({
		Text = "",
		FontFace = F.Meta,
		TextSize = 26,
		TextColor3 = Color.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromOffset(LEFT_W - 160, 18),
		Size = UDim2.fromOffset(128, 56),
		Parent = boardCard,
	})
	local boardRows = Create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(24, 86),
		Size = UDim2.fromOffset(LEFT_W - 48, BODY_H - 100),
		Parent = boardCard,
	})
	local BOARD_ROW_H = math.floor((BODY_H - 100) / BOARD_ROWS)

	---------------------------------------------------------------- live servers
	local RIGHT_X = LEFT_W + GAP
	local RIGHT_W = innerW - RIGHT_X
	local roomCard = card(RIGHT_X, RIGHT_W)
	label({
		Text = "LIVE SERVERS",
		FontFace = F.Title,
		TextSize = 42,
		Position = UDim2.fromOffset(32, 18),
		Size = UDim2.fromOffset(600, 56),
		Parent = roomCard,
	})
	local roomCount = label({
		Text = "",
		FontFace = F.Meta,
		TextSize = 26,
		TextColor3 = Color.TextMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Position = UDim2.fromOffset(RIGHT_W - 432, 18),
		Size = UDim2.fromOffset(400, 56),
		Parent = roomCard,
	})
	local roomRows = Create("Frame", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(24, 86),
		Size = UDim2.fromOffset(RIGHT_W - 48, BODY_H - 100),
		Parent = roomCard,
	})
	local ROOM_ROW_H = math.floor((BODY_H - 100) / ROOM_ROWS)

	---------------------------------------------------------------- ticker
	local ticker = Create("Frame", {
		BackgroundColor3 = Color.Panel,
		Position = UDim2.fromOffset(0, innerH - TICKER_H),
		Size = UDim2.fromOffset(innerW, TICKER_H),
		ClipsDescendants = true,
		Children = {
			corner(18),
			Create("UIStroke", { Color = Color.Gold, Thickness = 2 }),
		},
		Parent = inner,
	})
	local tickerTrack = Create("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Parent = ticker,
	})
	Create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = tickerTrack,
	})
	-- One copy of the ticker line: a row of plain labels (gold labels, white text).
	-- Two copies sit side by side so the scroll can wrap without a gap.
	local function tickerCopy(order)
		return Create("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, TICKER_H),
			LayoutOrder = order,
			Children = {
				Create("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = tickerTrack,
		})
	end
	local copyA, copyB = tickerCopy(1), tickerCopy(2)

	---------------------------------------------------------------- state
	local boards = {}
	local rooms = {}
	local boardIndex = 1

	local function rankColor(rank: number): Color3
		return if rank == 1 then Color.Gold elseif rank <= 3 then Color.GoldSoft else Color.TextMuted
	end

	local function clear(frame)
		for _, child in frame:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function emptyNote(parent, text)
		label({
			Text = text,
			FontFace = F.Body,
			TextSize = 32,
			TextColor3 = Color.TextMuted,
			TextWrapped = true,
			TextYAlignment = Enum.TextYAlignment.Top,
			Position = UDim2.fromOffset(8, 12),
			Size = UDim2.new(1, -16, 0, 120),
			Parent = parent,
		})
	end

	local function renderBoard()
		clear(boardRows)
		local board = Leaderboards.list[boardIndex]
		boardTitle.Text = board.title
		boardPage.Text = `{boardIndex} / {#Leaderboards.list}`
		local entries = boards[board.id]
		if data:GetAttribute("BoardsOk") == false and not entries then
			emptyNote(boardRows, "Leaderboards can't load in this server right now.")
			return
		end
		if not entries or #entries == 0 then
			emptyNote(boardRows, "No one on this board yet. Play to get on it.")
			return
		end
		for i, entry in entries do
			if i > BOARD_ROWS then
				break
			end
			local isMe = entry.userId == player.UserId
			local row = Create("Frame", {
				BackgroundColor3 = Color.CardRaised,
				BackgroundTransparency = if isMe then 0 else 1,
				Position = UDim2.fromOffset(0, (i - 1) * BOARD_ROW_H),
				Size = UDim2.new(1, 0, 0, BOARD_ROW_H - 6),
				Children = { corner(14) },
				Parent = boardRows,
			})
			label({
				Text = `{entry.rank}`,
				FontFace = F.Title,
				TextSize = 34,
				TextColor3 = rankColor(entry.rank),
				TextXAlignment = Enum.TextXAlignment.Center,
				Size = UDim2.new(0, 64, 1, 0),
				Parent = row,
			})
			local avatarSize = BOARD_ROW_H - 18
			Create("ImageLabel", {
				BackgroundColor3 = Color.Card,
				Image = `rbxthumb://type=AvatarHeadShot&id={entry.userId}&w=150&h=150`,
				Position = UDim2.new(0, 72, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
				Size = UDim2.fromOffset(avatarSize, avatarSize),
				Children = { corner(avatarSize // 2) },
				Parent = row,
			})
			label({
				Text = entry.name,
				FontFace = F.BodyStrong,
				TextSize = 34,
				Position = UDim2.fromOffset(72 + avatarSize + 18, 0),
				Size = UDim2.new(1, -(72 + avatarSize + 18 + 200), 1, 0),
				Parent = row,
			})
			label({
				Text = Leaderboards.format(board, entry.value),
				FontFace = F.Heading,
				TextSize = 32,
				TextColor3 = Color.GoldSoft,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -16, 0, 0),
				Size = UDim2.new(0, 190, 1, 0),
				Parent = row,
			})
		end
	end

	local joining = false
	local function join(entry)
		if joining then
			return
		end
		joining = true
		task.spawn(function()
			local ok, result = pcall(NetClient.invoke, "Room_Join", entry.id)
			if ok and type(result) == "table" and result.ok then
				Toast.show(`Taking you to {entry.name}`, "info", 4)
				return -- the teleport follows
			end
			joining = false
			local message = if ok
					and type(result) == "table"
					and type(result.message) == "string"
				then result.message
				else "Too many requests. Wait a moment."
			Toast.show(message, "error", 4)
		end)
	end
	NetClient.on("Teleport_Failed", function()
		joining = false
	end)

	local function renderRooms()
		clear(roomRows)
		local players = 0
		for _, entry in rooms do
			players += entry.players
		end
		roomCount.Text = if #rooms == 1 then "1 room open" else `{#rooms} rooms open`
		liveText.Text = if players == 1
			then "1 player in rooms right now"
			else `{players} players in rooms right now`
		liveDot.Position = UDim2.fromOffset(innerW - liveText.TextBounds.X - 18, 45)
		if data:GetAttribute("RoomsOk") == false and #rooms == 0 then
			emptyNote(roomRows, "The server list can't load right now. It will try again in a few seconds.")
			return
		end
		if #rooms == 0 then
			emptyNote(roomRows, "No rooms are open right now. Open Servers at the top left to start one.")
			return
		end
		for i, entry in rooms do
			if i > ROOM_ROWS then
				break
			end
			local row = Create("Frame", {
				BackgroundColor3 = Color.Card,
				Position = UDim2.fromOffset(0, (i - 1) * ROOM_ROW_H),
				Size = UDim2.new(1, 0, 0, ROOM_ROW_H - 10),
				Children = { corner(16) },
				Parent = roomRows,
			})
			local activity = Activities.byId[entry.activityId]
			label({
				Text = entry.name,
				FontFace = F.Heading,
				TextSize = 34,
				Position = UDim2.fromOffset(24, 6),
				Size = UDim2.new(1, -460, 0.55, 0),
				Parent = row,
			})
			label({
				Text = `Hosted by {entry.hostName}  ·  {if activity
					then activity.displayName
					else entry.activityId}`,
				FontFace = F.Meta,
				TextSize = 24,
				TextColor3 = Color.TextMuted,
				Position = UDim2.new(0, 24, 0.55, -4),
				Size = UDim2.new(1, -460, 0.4, 0),
				Parent = row,
			})
			local full = entry.players >= entry.maxPlayers
			label({
				Text = `{entry.players}/{entry.maxPlayers}`,
				FontFace = F.Heading,
				TextSize = 32,
				TextColor3 = if full then Color.TextMuted else Color.Text,
				TextXAlignment = Enum.TextXAlignment.Right,
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -220, 0, 0),
				Size = UDim2.new(0, 160, 1, 0),
				Parent = row,
			})
			local button = Create("TextButton", {
				Text = if full then "Full" else "Join",
				FontFace = F.Button,
				TextSize = 30,
				AutoButtonColor = not full,
				Active = not full,
				BackgroundColor3 = if full then Color.CardRaised else Color.Gold,
				TextColor3 = if full then Color.TextMuted else Color.TextOnGold,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -20, 0.5, 0),
				Size = UDim2.fromOffset(180, ROOM_ROW_H - 34),
				Children = { corner(12) },
				Parent = row,
			})
			if not full then
				button.Activated:Connect(function()
					join(entry)
				end)
			end
		end
	end

	type Piece = { text: string, color: Color3 }

	local function fillCopy(copy: Frame, pieces: { Piece })
		clear(copy)
		for i, piece in pieces do
			label({
				Text = piece.text,
				FontFace = F.Heading,
				TextSize = 36,
				TextColor3 = piece.color,
				TextTruncate = Enum.TextTruncate.None,
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, TICKER_H),
				LayoutOrder = i,
				Parent = copy,
			})
		end
	end

	local function renderTicker()
		local pieces: { Piece } = {}
		local function add(tag: string, text: string)
			table.insert(pieces, { text = `      {tag}   `, color = Color.Gold })
			table.insert(pieces, { text = `{text}      `, color = Color.Text })
			table.insert(pieces, { text = "|", color = Color.TextMuted })
		end
		for _, board in Leaderboards.list do
			local entries = boards[board.id]
			if entries and entries[1] then
				local names = {}
				for i = 1, math.min(3, #entries) do
					local e = entries[i]
					table.insert(names, `{i}. {e.name} {Leaderboards.format(board, e.value)}`)
				end
				add(board.tickerLabel, table.concat(names, "     "))
			end
		end
		for i, entry in rooms do
			if i > 4 then
				break
			end
			add("LIVE NOW", `{entry.name} hosted by {entry.hostName}  {entry.players}/{entry.maxPlayers}`)
		end
		if #pieces == 0 then
			add("WELCOME TO HIGH ROLLERS", "Open Servers at the top left to start a room")
		end
		fillCopy(copyA, pieces)
		fillCopy(copyB, pieces)
	end

	local function readData()
		boards = decode(data:GetAttribute("Boards"), {})
		rooms = decode(data:GetAttribute("Rooms"), {})
		renderBoard()
		renderRooms()
		renderTicker()
	end

	data.AttributeChanged:Connect(readData)
	gui.Parent = player:WaitForChild("PlayerGui")
	readData()

	-- Cycle the leaderboard.
	task.spawn(function()
		while gui.Parent do
			task.wait(BOARD_CYCLE)
			boardIndex = boardIndex % #Leaderboards.list + 1
			if Motion.isReduced() then
				renderBoard()
			else
				renderBoard()
				boardRows.Position = UDim2.fromOffset(24, 110)
				TweenService:Create(boardRows, TweenInfo.new(0.3), { Position = UDim2.fromOffset(24, 86) })
					:Play()
			end
		end
	end)

	-- Scroll the ticker: two copies side by side, wrapped by one copy's width.
	local offset = 0
	RunService.RenderStepped:Connect(function(dt)
		local width = copyA.AbsoluteSize.X
		if width <= 0 or Motion.isReduced() then
			tickerTrack.Position = UDim2.fromOffset(0, 0)
			return
		end
		offset -= TICKER_SPEED * dt
		if offset <= -width then
			offset += width
		end
		tickerTrack.Position = UDim2.fromOffset(offset, 0)
	end)
end

return LoungeScreen
