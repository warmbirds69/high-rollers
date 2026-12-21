--!nonstrict
-- Called Bluff in the 3D room: for every player in the match, face-down cards and a
-- stack of life chips at their seat's card area, a robot badge floating over the
-- seats played by AI (no avatar, ayds), a gold claim bubble over whoever made the
-- last claim, and a cards-up reveal after a call. Also the left-rail button that
-- starts a match. Draws only what the server sends (Bluff_State / Bluff_Reveal).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Create = require(script.Parent.Parent.UI.Core.Create)
local Style = require(script.Parent.Parent.UI.Core.Style)
local Toast = require(script.Parent.Parent.UI.Components.Toast)
local BluffHud = require(script.Parent.Parent.UI.Screens.BluffHud)

local CalledBluffTable = {}

local CARD = Vector3.new(0.34, 0.03, 0.5)
local CARD_BACK = Color3.fromRGB(50, 32, 92)
local CARD_FACE = Color3.fromRGB(245, 240, 230)
local LIFE = Color3.fromRGB(123, 79, 224)

local map: Model
local tableSeats: { BasePart }
local folder: Folder
local seats: { [number]: Model } = {} -- seat index -> drawn model
local revealing = false

local function cardArea(seat: number): BasePart?
	local markers = map:FindFirstChild("Markers")
	local area = markers and markers:FindFirstChild(`CardArea_{seat}`)
	return if area and area:IsA("BasePart") then area else nil
end

local function part(props): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		p[k] = v
	end
	return p
end

local function badge(
	parent: Instance,
	adornee: BasePart,
	text: string,
	offset: number,
	name: string,
	gold: boolean
)
	return Create("BillboardGui", {
		Name = name,
		Adornee = adornee,
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(0, 34),
		StudsOffsetWorldSpace = Vector3.new(0, offset, 0),
		MaxDistance = 140,
		Parent = parent,
		Children = {
			Create("TextLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(34, 34),
				BackgroundColor3 = if gold then Theme.Color.Gold else Theme.Color.Base,
				BackgroundTransparency = 0.1,
				Text = text,
				TextSize = 18,
				TextColor3 = if gold then Theme.Color.TextOnGold else Theme.Color.Text,
				FontFace = Theme.Font.BodyStrong,
				Children = {
					Style.corner(Theme.Radius.Pill),
					Style.stroke(if gold then Theme.Color.GoldSoft else Theme.Color.Text, 1.5, 0.2),
					Style.padding(0, 8, 0, 8),
				},
			}),
		},
	})
end

local function clear(seat: number)
	local model = seats[seat]
	if model then
		model:Destroy()
		seats[seat] = nil
	end
end

-- Draws one player's spot: cards (face down, or face up with `faces`), life chips,
-- a robot badge for AI and the claim bubble.
local function drawSeat(state, index: number, faces: { number }?)
	local p = state.players[index]
	local area = cardArea(p.seat)
	clear(p.seat)
	if not area then
		return
	end
	local model = Instance.new("Model")
	model.Name = `Bluff_{p.seat}`
	local top = area.CFrame * CFrame.new(0, area.Size.Y / 2 + CARD.Y / 2 + 0.01, 0)
	local count = if faces then #faces else p.cards
	for c = 1, count do
		local x = (c - (count + 1) / 2) * (CARD.X + 0.06)
		local cf = top
			* CFrame.new(x, c * 0.002, 0)
			* CFrame.Angles(0, math.rad((c - (count + 1) / 2) * 4), 0)
		local face = faces and faces[c]
		local card = part({
			Name = `Card{c}`,
			Size = CARD,
			CFrame = cf,
			Color = if face then CARD_FACE else CARD_BACK,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
		if face then
			local gui = Create("SurfaceGui", {
				Face = Enum.NormalId.Top,
				PixelsPerStud = 120,
				LightInfluence = 0,
				Parent = card,
				Children = {
					Create("TextLabel", {
						BackgroundTransparency = 1,
						Size = UDim2.fromScale(1, 1),
						Text = BluffHud.cardText(face),
						TextScaled = true,
						Rotation = 180,
					}),
				},
			})
			gui.Name = "Face"
		else
			part({
				Name = "Trim",
				Size = Vector3.new(CARD.X - 0.08, 0.005, CARD.Z - 0.08),
				CFrame = cf * CFrame.new(0, CARD.Y / 2 + 0.003, 0),
				Color = Theme.Color.Gold,
				Material = Enum.Material.Metal,
				Transparency = 0.55,
				Parent = model,
			})
		end
	end
	-- Life chips at the right of the card area.
	local base = area.CFrame * CFrame.new(area.Size.X / 2 + 0.3, area.Size.Y / 2, 0.2)
	for l = 1, p.lives do
		part({
			Name = `Life{l}`,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.09, 0.42, 0.42),
			CFrame = base * CFrame.new(0, 0.045 + (l - 1) * 0.095, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = LIFE,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
	end
	local anchor = tableSeats[p.seat]
	if p.bot and anchor then
		badge(model, anchor, BluffHud.BOT_EMOJI, 4.2, "Robot", false)
	end
	local claim = state.claim
	if claim and claim.by == index and not faces then
		badge(model, area, BluffHud.claimText(claim), 2.4, "Claim", true)
	end
	if state.turn == index and state.phase == "claim" and not revealing then
		local glow = Instance.new("Highlight")
		glow.FillTransparency = 1
		glow.OutlineColor = Theme.Color.Gold
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Parent = model
	end
	model.Parent = folder
end

local lastState = nil

local function drawAll(state)
	lastState = state
	for seat in seats do
		clear(seat)
	end
	if not (state and state.active) then
		return
	end
	for i in state.players do
		drawSeat(state, i, nil)
	end
end

local function onReveal(data)
	if type(data) ~= "table" or not lastState then
		return
	end
	revealing = true
	for i, hand in data.hands do
		local player = lastState.players[i]
		if player then
			drawSeat(lastState, i, hand)
			-- Flip-in: cards rise and settle.
			local model = seats[player.seat]
			if model then
				for _, card in model:GetChildren() do
					if card:IsA("BasePart") and string.sub(card.Name, 1, 4) == "Card" then
						local goal = card.CFrame
						card.CFrame = goal * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.rad(180))
						TweenService
							:Create(card, TweenInfo.new(0.45, Enum.EasingStyle.Back), { CFrame = goal })
							:Play()
					end
				end
			end
		end
	end
	local claim = data.claim
	local caller = data.names[data.caller] or "?"
	local loser = data.names[data.loser] or "?"
	local truth = if data.actual >= claim.count then "It was TRUE" else "It was a BLUFF"
	Toast.show(
		`{caller} called it: {BluffHud.claimText(claim)}. {truth} ({data.actual} on the table). {loser} loses a chip{if data.eliminated
			then " and is out"
			else ""}.`,
		"info",
		6
	)
	task.delay(4.6, function()
		revealing = false
		drawAll(lastState)
	end)
end

function CalledBluffTable.start(roomMap: Model, context, rail)
	map = roomMap
	tableSeats = context.tableSeats
	folder = Instance.new("Folder")
	folder.Name = "HR_CalledBluff"
	folder.Parent = workspace

	NetClient.on("Bluff_State", function(state)
		if type(state) ~= "table" then
			return
		end
		BluffHud.render(state)
		if not revealing then
			drawAll(state)
		else
			lastState = state
		end
	end)
	NetClient.on("Bluff_Reveal", onReveal)

	if rail then
		local button = rail:add("CalledBluff", "star", "Play Called Bluff at the table", 4)
		button.Activated:Connect(function()
			if lastState and lastState.active then
				Toast.show("A match is already running at the table.", "info", 3)
				return
			end
			local ok, result = pcall(NetClient.invoke, "Bluff_Start")
			if not (ok and type(result) == "table" and result.ok) then
				Toast.show(
					if ok
							and type(result) == "table"
							and result.message
						then result.message
						else "Couldn't start a match.",
					"error",
					4
				)
			end
		end)
	end
end

return CalledBluffTable
