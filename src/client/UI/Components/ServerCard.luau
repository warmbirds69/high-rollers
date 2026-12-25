--!nonstrict
-- One open server in the server list, after ayds's reference: a wide dark card with the
-- room's picture fading in from the right.
--   left    the host's picture and names, under tags for the language, game and room
--   middle  the server's name and the faces of who else is inside
--   bottom  how many players are from which country
--   right   the Join box with the player count
-- A server that opened recently has a red NEW star on its top right corner.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Games = require(ReplicatedStorage.Shared.Config.Games)
local ServerList = require(ReplicatedStorage.Shared.Room.ServerList)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Motion = require(script.Parent.Parent.Core.Motion)
local Interact = require(script.Parent.Parent.Core.Interact)
local Avatar = require(script.Parent.Avatar)

export type Props = {
	entry: any, -- RoomIndex.Entry; a room on an older version may lack the newer fields
	isHere: boolean, -- the server the player is in
	isNew: boolean,
	layoutOrder: number,
}

export type ServerCard = {
	Instance: Frame,
	Join: Signal.Signal<>,
	setJoining: (self: ServerCard, joining: boolean) -> (),
}

local ServerCard = {}

ServerCard.HEIGHT = 176

local WHITE = Color3.new(1, 1, 1)
local PAD = 12
local HOST_W = 136 -- column with the host's picture and names
local HOST_SIZE = 62
local FACE = 34
local JOIN_W, JOIN_H = 164, 84
local BURST = 42

-- White for what the server is about, dark for the room it is in.
local function pill(text: string, dark: boolean, order: number): Frame
	return Create("Frame", {
		Name = "Pill",
		BackgroundColor3 = if dark then Theme.Color.CardRaised else WHITE,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, 22),
		LayoutOrder = order,
		Children = {
			Style.corner(7),
			Style.padding(0, 8),
			Style.text("Label", text, {
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromScale(0, 1),
				TextSize = 13,
				TextColor3 = if dark then Theme.Color.Text else Theme.Color.Base,
			}),
		},
	})
end

local function row(name: string, position: UDim2, height: number, gap: number, children: { any }): Frame
	return Create("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Position = position,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromOffset(0, height),
		ZIndex = 3,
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

-- One line of a fixed width that ends in "..." when it doesn't fit.
local function line(kind, text: string, size: UDim2, props: { [string]: any })
	props.AutomaticSize = Enum.AutomaticSize.None
	props.TextTruncate = Enum.TextTruncate.AtEnd
	props.Size = size
	props.ZIndex = 3
	return Style.text(kind, text, props)
end

-- A twelve-pointed star made of three turned squares. In its own CanvasGroup because a
-- scrolling list doesn't clip turned objects.
local function newBadge(): CanvasGroup
	local pieces: { any } = {
		Style.text("Title", "NEW", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Rotation = 12,
			TextColor3 = WHITE,
			TextSize = 14,
			ZIndex = 2,
		}),
	}
	for i = 0, 2 do
		table.insert(
			pieces,
			Create("Frame", {
				Name = "Points",
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = Theme.Color.Danger,
				BorderSizePixel = 0,
				Position = UDim2.fromScale(0.5, 0.5),
				Rotation = i * 30,
				Size = UDim2.fromOffset(BURST, BURST),
			})
		)
	end
	return Create("CanvasGroup", {
		Name = "New",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Position = UDim2.new(1, -18, 0, 18),
		Size = UDim2.fromOffset(BURST * 1.5, BURST * 1.5),
		ZIndex = 5,
		Children = pieces,
	})
end

local function tags(entry, env): { any }
	local list: { any } = {}
	local language = ServerList.language(entry.language)
	if language then
		table.insert(list, pill(language.flag, false, 1))
	end
	local playing = Games.byId[entry.game or ""]
	table.insert(list, pill(if playing then playing.name else "Just chatting", false, 2))
	if env then
		table.insert(list, pill(env.displayName, true, 3))
	end
	return list
end

local function faces(entry): { any }
	local list: { any } = {}
	local guests = entry.guests or {}
	for i, userId in guests do
		table.insert(list, Avatar.new({ userId = userId, size = FACE, layoutOrder = i }).Instance)
	end
	local rest = entry.players - 1 - #guests
	if rest > 0 and #guests > 0 then
		table.insert(
			list,
			Style.text("BodyStrong", `+{rest}`, { LayoutOrder = 100, TextColor3 = Theme.Color.TextMuted })
		)
	end
	return list
end

local function countries(entry): { any }?
	local all = entry.countries or {}
	if #all == 0 then
		return nil
	end
	local list: { any } = { Style.text("BodyStrong", "Players from", { LayoutOrder = 0 }) }
	local rest = 0
	for i, country in all do
		if i <= ServerList.COUNTRIES_SHOWN then
			table.insert(list, pill(`{ServerList.flag(country.code) or ""} {country.count}`, false, i))
		else
			rest += country.count
		end
	end
	if rest > 0 then
		table.insert(list, pill(`+{rest}`, true, 100))
	end
	return list
end

function ServerCard.new(props: Props): ServerCard
	local entry = props.entry
	local env = Environments.byId[entry.environmentId]
	local full = entry.players >= entry.maxPlayers
	local blocked = full or props.isHere
	local join = Signal.new() :: Signal.Signal<>
	local joining = false

	------------------------------------------------ the Join box
	local joinWord = if props.isHere then "YOU'RE HERE" elseif full then "FULL" else "JOIN"
	local joinLabel = Style.text("Title", "", {
		Name = "Label",
		AutomaticSize = Enum.AutomaticSize.None,
		Size = UDim2.fromScale(1, 1),
		TextColor3 = if blocked then Theme.Color.TextMuted else Theme.Color.GoldBright,
		TextSize = if props.isHere then 18 else 23,
		TextXAlignment = Enum.TextXAlignment.Center,
	})
	Chunky.ink(joinLabel, 2)
	local function showWord()
		joinLabel.Text = if joining then "JOINING..." else `{joinWord}\n{entry.players} / {entry.maxPlayers}`
	end
	showWord()

	local rim = Chunky.rim(if blocked then Theme.Color.Rim else WHITE)
	local scale = Create("UIScale", {})
	local box: TextButton = Create("TextButton", {
		Name = "Join",
		Text = "",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -PAD - JOIN_W / 2, 0.5, 6),
		Size = UDim2.fromOffset(JOIN_W, JOIN_H),
		BackgroundColor3 = Theme.Color.Base,
		BackgroundTransparency = 0.35,
		ZIndex = 4,
		Children = { Style.corner(Theme.Radius.Control), rim, scale, joinLabel },
	})
	local hovering, focused = false, false
	local function refresh()
		local lit = (hovering or focused) and not blocked
		Motion.play(box, "Hover", {
			BackgroundColor3 = if lit then Theme.Color.Purple else Theme.Color.Base,
			BackgroundTransparency = if lit then 0.15 else 0.35,
		})
		rim.Color = if focused then Theme.Color.Gold elseif blocked then Theme.Color.Rim else WHITE
	end
	Interact.attach(box, {
		hover = function(v)
			hovering = v
			refresh()
		end,
		press = function(v)
			Motion.play(scale, "Press", { Scale = if v and not blocked then Theme.PressScale else 1 })
		end,
		focus = function(v)
			focused = v
			refresh()
		end,
	})
	box.Selectable = not blocked
	box.Activated:Connect(function()
		if not blocked and not joining then
			join:Fire()
		end
	end)

	------------------------------------------------ everything else
	local host = Avatar.new({ userId = entry.hostUserId, size = HOST_SIZE, ring = "gold", role = "Host" })
	host.Instance.AnchorPoint = Vector2.new(0.5, 0)
	host.Instance.Position = UDim2.fromOffset(PAD + HOST_W / 2, 42)
	host.Instance.ZIndex = 3

	local middle = PAD + HOST_W + 10
	local card: Frame = Create("Frame", {
		Name = "Server",
		BackgroundColor3 = Theme.Color.Base,
		Size = UDim2.new(1, 0, 0, ServerCard.HEIGHT),
		LayoutOrder = props.layoutOrder,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(2),
			Create("ImageLabel", {
				Name = "Picture",
				AnchorPoint = Vector2.new(1, 0),
				BackgroundTransparency = 1,
				Image = if env and env.picture ~= 0 then `rbxassetid://{env.picture}` else "",
				Position = UDim2.fromScale(1, 0),
				ScaleType = Enum.ScaleType.Crop,
				Size = UDim2.fromScale(0.62, 1),
				Children = {
					Style.corner(Theme.Radius.Card),
					Create("UIGradient", {
						Transparency = NumberSequence.new({
							NumberSequenceKeypoint.new(0, 1),
							NumberSequenceKeypoint.new(0.55, 0.35),
							NumberSequenceKeypoint.new(1, 0.1),
						}),
					}),
				},
			}),
			-- The edge on its own frame, so it is drawn over the picture.
			Create("Frame", {
				Name = "Edge",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 2,
				Children = {
					Style.corner(Theme.Radius.Card),
					Chunky.rim(if props.isHere then Theme.Color.Gold else nil),
				},
			}),
			row("Tags", UDim2.fromOffset(PAD, 10), 22, 6, tags(entry, env)),
			host.Instance,
			line("Heading", entry.hostDisplayName or entry.hostName, UDim2.fromOffset(HOST_W, 20), {
				Name = "HostName",
				Position = UDim2.fromOffset(PAD, 107),
				TextSize = 16,
				TextXAlignment = Enum.TextXAlignment.Center,
			}),
			line("Meta", `@{entry.hostName}`, UDim2.fromOffset(HOST_W, 16), {
				Name = "HostUsername",
				Position = UDim2.fromOffset(PAD, 126),
				TextXAlignment = Enum.TextXAlignment.Center,
			}),
			line("Heading", `"{entry.name}"`, UDim2.new(1, -middle - JOIN_W - PAD * 2, 0, 22), {
				Name = "ServerName",
				Position = UDim2.fromOffset(middle, 48),
				TextSize = 17,
				Children = { Chunky.ink() },
			}),
			row("Faces", UDim2.fromOffset(middle + 2, 78), FACE, 7, faces(entry)),
			box,
		},
	})
	local from = countries(entry)
	if from then
		row("Countries", UDim2.fromOffset(PAD, 146), 22, 6, from).Parent = card
	end
	if props.isNew then
		newBadge().Parent = card
	end

	local self = { Instance = card, Join = join } :: ServerCard

	function self:setJoining(value: boolean)
		joining = value
		showWord()
	end

	return self
end

return ServerCard
