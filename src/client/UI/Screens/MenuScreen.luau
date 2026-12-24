--!nonstrict
-- The first screen of HIGH ROLLERS, over the live Gold Room (Controllers/MenuBackdrop):
--   left    the logo and three big buttons: create a room, join a room, enter a code
--   right   the busiest live rooms, each with a Join button (gives way to the chat)
--   bottom  a strip that scrolls the top chips, the other leaders and the live rooms
-- Data comes from ReplicatedStorage.HR_Lounge (MenuService). Nothing here is made up:
-- with no rooms or no leaders it says so or leaves them out.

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
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Layers = require(script.Parent.Parent.Core.Layers)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)
local ScreenState = require(script.Parent.Parent.Core.ScreenState)
local Viewport = require(script.Parent.Parent.Core.Viewport)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Button = require(script.Parent.Parent.Components.Button)
local Toast = require(script.Parent.Parent.Components.Toast)

local MenuScreen = {}

export type Actions = { create: () -> (), browse: () -> (), code: () -> () }

local LOGO = "rbxassetid://128544663756858" -- the loading screen's logo
local LOGO_ASPECT = 1024 / 683
local STRIP_SPEED = 60 -- pixels per second
local STRIP_ROOMS = 4
local STRIP_COPIES = 8 -- most copies of the strip's line side by side

local Color = Theme.Color
local WHITE = Color3.new(1, 1, 1)

local function decode(text: any): any
	if type(text) ~= "string" or text == "" then
		return {}
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, text)
	return if ok and type(value) == "table" then value else {}
end

local function clear(frame: Instance)
	for _, child in frame:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function plural(n: number, one: string, many: string): string
	return `{n} {if n == 1 then one else many}`
end

-- A dark fade in from one side of the screen, so the UI reads over the room.
local function shade(parent: Instance, props: { [string]: any }, rotation: number, from: number)
	local frame = Create("Frame", {
		BackgroundColor3 = Color.Base,
		BorderSizePixel = 0,
		Children = {
			Create("UIGradient", {
				Rotation = rotation,
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, from),
					NumberSequenceKeypoint.new(0.45, from + (1 - from) * 0.4),
					NumberSequenceKeypoint.new(1, 1),
				}),
			}),
		},
	})
	for key, value in props do
		frame[key] = value
	end
	frame.Parent = parent
end

type Look = { title: string, note: string, art: string, fill: Color3, rim: Color3 }

-- One of the three big buttons. The slot keeps its place in the list while the button
-- inside it slides out on hover.
local function bigButton(look: Look, order: number, width: number, phone: boolean, run: () -> ())
	local height = if phone then 54 else 76
	local art = if phone then 36 else 52
	local scale = Create("UIScale", {})
	local rim: UIStroke
	local button: TextButton = Create("TextButton", {
		Name = "Button",
		Text = "",
		BackgroundColor3 = look.fill,
		Size = UDim2.fromScale(1, 1),
		Children = {
			Style.corner(Theme.Radius.Panel),
			scale,
			Style.art(look.art, art, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(0, height / 2 + 6, 0.5, -2),
			}),
			Create("Frame", {
				Name = "Text",
				BackgroundTransparency = 1,
				Position = UDim2.fromOffset(height + 14, -2),
				Size = UDim2.new(1, -height - 14, 1, 0),
				Children = {
					Style.list(
						Enum.FillDirection.Vertical,
						1,
						Enum.HorizontalAlignment.Left,
						Enum.VerticalAlignment.Center
					),
				},
			}),
		},
	})
	local title = Style.text("Title", look.title, {
		TextSize = if phone then 19 else 24,
		TextColor3 = WHITE,
		LayoutOrder = 1,
		Parent = button:FindFirstChild("Text"),
	})
	Chunky.ink(title, 2)
	if not phone then
		local note = Style.text("BodyStrong", look.note, {
			TextSize = 16,
			TextColor3 = WHITE,
			LayoutOrder = 2,
			Parent = button:FindFirstChild("Text"),
		})
		Chunky.ink(note, 1).Transparency = 0.35
	end
	rim = Chunky.dress(button, look.rim)

	local hovering, focused = false, false
	local function refresh()
		local lit = hovering or focused
		Motion.play(button, "Hover", {
			BackgroundColor3 = if lit then look.fill:Lerp(WHITE, 0.18) else look.fill,
			Position = UDim2.fromOffset(if lit then 10 else 0, 0),
		})
		rim.Color = if focused then WHITE else look.rim
	end
	Interact.attach(button, {
		hover = function(v)
			hovering = v
			refresh()
		end,
		press = function(v)
			Motion.play(scale, "Press", { Scale = if v then Theme.PressScale else 1 })
		end,
		focus = function(v)
			focused = v
			refresh()
		end,
	})
	button.Activated:Connect(run)

	return Create("Frame", {
		Name = look.title,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, height),
		LayoutOrder = order,
		Children = { button },
	})
end

-- The bottom strip. Returns its frame and a function that fills it.
type Piece = { userId: number?, art: string?, text: string, value: string?, rank: number? }

local function newStrip(parent: Instance, height: number, phone: boolean)
	local textSize = if phone then 14 else 18
	local face = if phone then 26 else 36
	local bar: Frame = Create("Frame", {
		Name = "Strip",
		BackgroundColor3 = Color.Panel,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, height),
		ClipsDescendants = true,
		Children = {
			Create("Frame", {
				Name = "Edge",
				BackgroundColor3 = Color.Gold,
				BorderSizePixel = 0,
				Size = UDim2.new(1, 0, 0, 3),
				ZIndex = 2,
			}),
		},
		Parent = parent,
	})
	local track: Frame = Create("Frame", {
		Name = "Track",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(0, 1),
		AutomaticSize = Enum.AutomaticSize.X,
		Children = { Style.list(Enum.FillDirection.Horizontal, 0) },
		Parent = bar,
	})
	local copies: { Frame } = {}

	local function row(gap: number, children: { any }): Frame
		return Create("Frame", {
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromScale(0, 1),
			Children = {
				Style.list(
					Enum.FillDirection.Horizontal,
					gap,
					Enum.HorizontalAlignment.Left,
					Enum.VerticalAlignment.Center
				),
				table.unpack(children),
			},
		})
	end

	local function heading(piece: Piece): Frame
		local tag: Frame = Create("Frame", {
			BackgroundColor3 = Color.PurpleDeep,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, height - 20),
			Children = {
				Style.corner(Theme.Radius.Pill),
				Style.stroke(Color.Gold, 2),
				Style.padding(0, 16, 0, 10),
				Style.list(
					Enum.FillDirection.Horizontal,
					8,
					Enum.HorizontalAlignment.Left,
					Enum.VerticalAlignment.Center
				),
				Style.art(piece.art :: string, face - 6, { LayoutOrder = 1 }),
				Style.text("Heading", piece.text, {
					TextSize = textSize - 2,
					TextColor3 = Color.GoldSoft,
					LayoutOrder = 2,
				}),
			},
		})
		return tag
	end

	local function entry(piece: Piece): Frame
		local children: { any } = {}
		if piece.rank then
			table.insert(
				children,
				Style.text("Heading", `{piece.rank}`, {
					TextSize = textSize + 2,
					TextColor3 = if piece.rank == 1
						then Color.GoldBright
						elseif piece.rank <= 3 then Color.GoldSoft
						else Color.TextMuted,
					LayoutOrder = 1,
				})
			)
		end
		if piece.userId then
			table.insert(
				children,
				Avatar.new({
					userId = piece.userId,
					size = face,
					ring = if piece.rank == 1 then "gold" else "none",
					layoutOrder = 2,
				}).Instance
			)
		end
		table.insert(children, Style.text("BodyStrong", piece.text, { TextSize = textSize, LayoutOrder = 3 }))
		if piece.value then
			table.insert(
				children,
				Style.text("Heading", piece.value, {
					TextSize = textSize - 1,
					TextColor3 = Color.GoldSoft,
					LayoutOrder = 4,
				})
			)
		end
		return row(9, children)
	end

	local shown: { Piece } = {}
	local signature = ""

	local function newCopy(index: number): Frame
		local children = {}
		for i, piece in shown do
			local item = if piece.art then heading(piece) else entry(piece)
			item.LayoutOrder = i
			table.insert(children, item)
		end
		local copy = row(if phone then 22 else 32, children)
		Style.padding(3, if phone then 22 else 32, 0, 0).Parent = copy
		copy.LayoutOrder = index
		copy.Parent = track
		return copy
	end

	-- Enough copies side by side that the line can wrap round without a gap.
	local function cover()
		local width = if copies[1] then copies[1].AbsoluteSize.X else 0
		if width <= 0 then
			return
		end
		local need = math.min(STRIP_COPIES, math.ceil(bar.AbsoluteSize.X / width) + 1)
		while #copies < need do
			table.insert(copies, newCopy(#copies + 1))
		end
	end

	local offset = 0
	RunService.RenderStepped:Connect(function(dt)
		local width = if copies[1] then copies[1].AbsoluteSize.X else 0
		if width <= 0 then
			return
		end
		cover()
		if Motion.isReduced() then
			offset = 0
		else
			offset = (offset + STRIP_SPEED * dt) % width
		end
		track.Position = UDim2.fromOffset(-math.floor(offset), 0)
	end)

	return bar,
		function(pieces: { Piece })
			-- The server sends fresh numbers every few seconds: only rebuild when the words change.
			local now = HttpService:JSONEncode(pieces)
			if now == signature then
				return
			end
			signature = now
			shown = pieces
			for _, copy in copies do
				copy:Destroy()
			end
			copies = { newCopy(1) }
		end
end

function MenuScreen.start(data: Folder, actions: Actions)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")

	local back: ScreenGui = Create("ScreenGui", {
		Name = "HR_MenuBack",
		DisplayOrder = 10,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.None,
	})
	local side = UDim2.fromScale(0.5, 1)
	shade(back, { Name = "Left", Size = side }, 0, 0.12)
	shade(back, {
		Name = "Right",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromScale(0.4, 1),
	}, 180, 0.35)
	shade(back, {
		Name = "Bottom",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromScale(1, 0.3),
	}, -90, 0.2)

	local gui: ScreenGui = Create("ScreenGui", {
		Name = "HR_Menu",
		DisplayOrder = 12,
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ClipToDeviceSafeArea = false, -- docked pieces use Layers.Edge
	})

	local rooms: { any } = {}
	local boards: { [string]: any } = {}
	local setStrip: ({ Piece }) -> () = function() end
	local renderRooms: () -> () = function() end
	local connections: { any } = {}

	---------------------------------------------------------------- joining
	local joining = false
	local function join(entry, button)
		if joining then
			return
		end
		joining = true
		button:setLoading(true)
		local result = NetClient.invoke("Room_Join", entry.id)
		if result and result.ok then
			Toast.show(`Taking you to {entry.name}`, "info", 4)
			return -- the teleport follows
		end
		joining = false
		button:setLoading(false)
		Toast.show(if result then result.message else "Too many requests. Wait a moment.", "error", 4)
	end
	NetClient.on("Teleport_Failed", function()
		joining = false
		renderRooms()
	end)

	---------------------------------------------------------------- layout
	local function build()
		for _, connection in connections do
			connection:Disconnect()
		end
		table.clear(connections)
		clear(gui)
		local oldStrip = back:FindFirstChild("Strip")
		if oldStrip then
			oldStrip:Destroy()
		end

		local phone = Viewport.isPhone()
		local stripHeight = if phone then 40 else 58
		local margin = if phone then 8 else 48
		local width = if phone then 300 else 400
		local listWidth = if phone then 330 else 400

		local bar, fill = newStrip(back, stripHeight, phone)
		setStrip = fill

		-- Room between the top bar and the strip.
		local area: Frame = Create("Frame", {
			Name = "Area",
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Parent = gui,
		})
		local function fitArea()
			local covered = gui.AbsolutePosition.Y + gui.AbsoluteSize.Y - bar.AbsolutePosition.Y
			area.Size = UDim2.new(1, 0, 1, -math.max(0, covered) - 10)
		end
		table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitArea))
		table.insert(connections, bar:GetPropertyChangedSignal("AbsolutePosition"):Connect(fitArea))
		task.defer(fitArea)
		local function most(): Vector2
			return Vector2.new(math.huge, math.max(1, area.AbsoluteSize.Y - 8))
		end

		------------------------------------------------ left: logo and buttons
		local logoWidth = if phone then 180 else 330
		local logo: ImageLabel = Create("ImageLabel", {
			Name = "Logo",
			BackgroundTransparency = 1,
			Image = LOGO,
			ScaleType = Enum.ScaleType.Fit,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
		})
		local left: Frame = Create("Frame", {
			Name = "Left",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, margin - Layers.Edge:get().X, 0.5, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromOffset(width, 0),
			Children = {
				Style.list(
					Enum.FillDirection.Vertical,
					if phone then 10 else 14,
					Enum.HorizontalAlignment.Center
				),
				Create("Frame", {
					Name = "LogoSlot",
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(logoWidth, logoWidth / LOGO_ASPECT),
					Children = { logo },
				}),
				bigButton({
					title = "CREATE A ROOM",
					note = "You're the host. Bring your friends.",
					art = "create",
					fill = Color.GoldBright,
					rim = Color.GoldBright:Lerp(WHITE, 0.5),
				}, 1, width, phone, actions.create),
				bigButton({
					title = "JOIN A ROOM",
					note = "See every open room.",
					art = "servers",
					fill = Color.PurpleBright,
					rim = Color.PurpleBright:Lerp(WHITE, 0.45),
				}, 2, width, phone, actions.browse),
				bigButton({
					title = "ENTER A CODE",
					note = "Join a friend's private room.",
					art = "key",
					fill = Color.ButtonDark,
					rim = Color.Gold,
				}, 3, width, phone, actions.code),
			},
			Parent = area,
		})
		local _, refitLeft = Layers.applyScale(left, nil, most)

		------------------------------------------------ right: live rooms
		local headline = Style.text("Heading", "LIVE ROOMS", { TextSize = if phone then 15 else 18 })
		local tally = Style.text("Meta", "", {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		local dot: Frame = Create("Frame", {
			BackgroundColor3 = Color.PurpleBright,
			Size = UDim2.fromOffset(10, 10),
			Children = { Style.corner(Theme.Radius.Pill) },
		})
		local list: Frame = Create("Frame", {
			Name = "List",
			BackgroundTransparency = 1,
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromScale(1, 0),
			LayoutOrder = 2,
			Children = { Style.list(Enum.FillDirection.Vertical, 8) },
		})
		local panel: Frame = Create("Frame", {
			Name = "LiveRooms",
			BackgroundColor3 = Color.Panel,
			BackgroundTransparency = 0.08,
			AnchorPoint = Vector2.new(1, 1),
			AutomaticSize = Enum.AutomaticSize.Y,
			Size = UDim2.fromOffset(listWidth, 0),
			Position = UDim2.new(1, Layers.Edge:get().Y - (if phone then 8 else 24), 1, -8),
			Children = {
				Style.corner(Theme.Radius.Panel),
				Chunky.outline(),
				Chunky.rim(Color.Gold),
				Style.padding(if phone then 10 else 14),
				Style.list(Enum.FillDirection.Vertical, 10),
				Create("Frame", {
					Name = "Header",
					BackgroundTransparency = 1,
					Size = UDim2.new(1, 0, 0, 24),
					LayoutOrder = 1,
					Children = {
						Create("Frame", {
							BackgroundTransparency = 1,
							Size = UDim2.fromScale(1, 1),
							Children = {
								Style.list(
									Enum.FillDirection.Horizontal,
									8,
									Enum.HorizontalAlignment.Left,
									Enum.VerticalAlignment.Center
								),
								dot,
								headline,
							},
						}),
						tally,
					},
				}),
				list,
			},
			Parent = area,
		})
		if not Motion.isReduced() then
			TweenService:Create(
				dot,
				TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
				{ BackgroundTransparency = 0.75 }
			):Play()
		end
		local _, refitRight = Layers.applyScale(panel, nil, most)
		table.insert(
			connections,
			area:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				refitLeft()
				refitRight()
			end)
		)

		-- The chat opens in the same corner, down to the bottom of the screen.
		local function makeWay()
			local open = ScreenState.ChatOpen:get()
			panel.Visible = not open
			bar.Visible = not (open and phone) -- too narrow to share the bottom row
			bar.Size = UDim2.new(1, -ScreenState.ChatWidth:get(), 0, stripHeight)
		end
		table.insert(connections, ScreenState.ChatWidth.Changed:Connect(makeWay))
		table.insert(connections, ScreenState.ChatOpen.Changed:Connect(makeWay))
		makeWay()

		local function card(entry, order: number): Frame
			local full = entry.players >= entry.maxPlayers
			local activity = Activities.byId[entry.activityId]
			local button = Button.new({
				text = if full then "Full" else "Join",
				variant = if full then "secondary" else "primary",
			})
			button:setDisabled(full)
			button.Instance.AnchorPoint = Vector2.new(1, 0.5)
			button.Instance.Position = UDim2.new(1, -10, 0.5, 0)
			button.Activated:Connect(function()
				join(entry, button)
			end)
			local host = Avatar.new({ userId = entry.hostUserId, size = 40, ring = "gold" })
			host.Instance.AnchorPoint = Vector2.new(0, 0.5)
			host.Instance.Position = UDim2.new(0, 10, 0.5, 0)
			local line = { AutomaticSize = Enum.AutomaticSize.None, TextTruncate = Enum.TextTruncate.AtEnd }
			local game = if activity then activity.displayName else entry.activityId
			return Create("Frame", {
				Name = "Room",
				BackgroundColor3 = Color.Card,
				Size = UDim2.new(1, 0, 0, 60),
				LayoutOrder = order,
				Children = {
					Style.corner(Theme.Radius.Card),
					Chunky.outline(2),
					Chunky.rim(),
					host.Instance,
					Create("Frame", {
						BackgroundTransparency = 1,
						Position = UDim2.fromOffset(60, 0),
						Size = UDim2.new(1, -60 - 88, 1, 0),
						Children = {
							Style.list(
								Enum.FillDirection.Vertical,
								2,
								Enum.HorizontalAlignment.Left,
								Enum.VerticalAlignment.Center
							),
							Style.text("BodyStrong", entry.name, {
								LayoutOrder = 1,
								Size = UDim2.new(1, 0, 0, 20),
								AutomaticSize = line.AutomaticSize,
								TextTruncate = line.TextTruncate,
							}),
							Style.text("Meta", `{entry.players}/{entry.maxPlayers} · {game}`, {
								LayoutOrder = 2,
								Size = UDim2.new(1, 0, 0, 16),
								AutomaticSize = line.AutomaticSize,
								TextTruncate = line.TextTruncate,
							}),
						},
					}),
					button.Instance,
				},
			})
		end

		-- Nobody has a room open (or the list can't load): say so, and offer to start one.
		local function empty(title: string, text: string, canCreate: boolean)
			local box: Frame = Create("Frame", {
				Name = "Empty",
				BackgroundColor3 = Color.Card,
				AutomaticSize = Enum.AutomaticSize.Y,
				Size = UDim2.fromScale(1, 0),
				Children = {
					Style.corner(Theme.Radius.Card),
					Chunky.outline(2),
					Chunky.rim(),
					Style.padding(if phone then 12 else 20),
					Style.list(Enum.FillDirection.Vertical, 8, Enum.HorizontalAlignment.Center),
					Style.art("seat", if phone then 40 else 64, { LayoutOrder = 1 }),
					Style.text("Heading", title, { LayoutOrder = 2, TextSize = 18 }),
					Style.text("Body", text, {
						LayoutOrder = 3,
						AutomaticSize = Enum.AutomaticSize.Y,
						Size = UDim2.fromScale(1, 0),
						TextColor3 = Color.TextMuted,
						TextWrapped = true,
						TextXAlignment = Enum.TextXAlignment.Center,
					}),
				},
				Parent = list,
			})
			if canCreate then
				local start = Button.new({
					text = "Open the first room",
					variant = "primary",
					art = "create",
					layoutOrder = 4,
				})
				start.Activated:Connect(actions.create)
				start.Instance.Parent = box
			end
		end

		local maxRows = if phone then 3 else 4
		renderRooms = function()
			if joining then
				return -- keep the button that is loading
			end
			clear(list)
			local players = 0
			for _, entry in rooms do
				players += entry.players
			end
			tally.Text = if #rooms == 0 then "" else plural(players, "player", "players")
			if #rooms == 0 then
				if data:GetAttribute("RoomsOk") == false then
					empty("Can't load rooms right now", "Trying again in a few seconds.", false)
				else
					empty("The tables are free", "Open a room and it shows up here for everyone.", true)
				end
				return
			end
			for i = 1, math.min(#rooms, maxRows) do
				card(rooms[i], i).Parent = list
			end
			if #rooms > maxRows then
				local more = Button.new({
					text = "See all rooms",
					variant = "secondary",
					width = UDim.new(1, 0),
					layoutOrder = 100,
				})
				more.Activated:Connect(actions.browse)
				more.Instance.Parent = list
			end
		end
		return logo
	end

	---------------------------------------------------------------- data
	local lastRooms = ""
	local function pieces(): { Piece }
		local line: { Piece } = {}
		for _, board in Leaderboards.list do
			local entries = boards[board.id]
			if entries and entries[1] then
				table.insert(line, { art = board.art, text = board.tickerLabel })
				for i = 1, math.min(board.shown, #entries) do
					local entry = entries[i]
					table.insert(line, {
						rank = entry.rank,
						userId = entry.userId,
						text = entry.name,
						value = Leaderboards.format(board, entry.value),
					})
				end
			end
		end
		if #rooms > 0 then
			table.insert(line, { art = "servers", text = "LIVE NOW" })
			for i = 1, math.min(STRIP_ROOMS, #rooms) do
				local entry = rooms[i]
				table.insert(line, {
					userId = entry.hostUserId,
					text = entry.name,
					value = `{entry.players}/{entry.maxPlayers}`,
				})
			end
		end
		if #line == 0 then
			table.insert(line, { art = "chip", text = "WELCOME TO HIGH ROLLERS" })
			table.insert(line, { text = "Win chips at the table to get your name up here" })
		end
		return line
	end
	local function read(force: boolean?)
		boards = decode(data:GetAttribute("Boards"))
		rooms = decode(data:GetAttribute("Rooms"))
		setStrip(pieces())
		local words = { tostring(data:GetAttribute("RoomsOk")) }
		for _, entry in rooms do
			table.insert(words, `{entry.id}:{entry.name}:{entry.players}:{entry.activityId}`)
		end
		local now = table.concat(words, "|")
		if force or now ~= lastRooms then
			lastRooms = now
			renderRooms()
		end
	end

	local logo = build()
	read(true)
	data.AttributeChanged:Connect(function()
		read()
	end)
	local wasPhone = Viewport.isPhone()
	local function rebuild()
		logo = build()
		read(true)
	end
	Viewport.Breakpoint.Changed:Connect(function()
		if Viewport.isPhone() ~= wasPhone then
			wasPhone = Viewport.isPhone()
			rebuild()
		end
	end)
	Layers.Edge.Changed:Connect(rebuild)

	-- The logo floats a little, as it does on the loading screen.
	RunService.RenderStepped:Connect(function()
		local t = if Motion.isReduced() then 0 else os.clock()
		logo.Position = UDim2.fromScale(0.5, 0.5 + math.sin(t * 0.8) * 0.02)
		logo.Rotation = math.sin(t * 0.5) * 1.2
	end)

	back.Parent = playerGui
	gui.Parent = playerGui
end

return MenuScreen
