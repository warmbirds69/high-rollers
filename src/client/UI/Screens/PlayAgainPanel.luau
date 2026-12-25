--!nonstrict
-- The vote on playing again, at the bottom of the screen after a match: the House Prize the
-- next one would have, two buttons for the people at the table, everyone's vote and the clock.
-- The audience sees it without the buttons. Draws what the server sends (Streak_Vote).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Streak = require(ReplicatedStorage.Shared.Games.Streak)
local NetClient = require(ReplicatedStorage.Shared.Net.Client)
local Avatar = require(script.Parent.Parent.Components.Avatar)
local Button = require(script.Parent.Parent.Components.Button)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local Create = require(script.Parent.Parent.Core.Create)
local Layers = require(script.Parent.Parent.Core.Layers)
local Style = require(script.Parent.Parent.Core.Style)

local PlayAgainPanel = {}

local WIDTH = 400
local PICTURE = 34
local RISE = 30 -- pixels it comes up from

local ui: any = nil
local state: any = nil
local faces: { [number]: any } = {} -- by UserId

local function row(order: number, gap: number, children: { Instance }): Frame
	local list = Style.list(
		Enum.FillDirection.Horizontal,
		gap,
		Enum.HorizontalAlignment.Center,
		Enum.VerticalAlignment.Center
	)
	table.insert(children, list)
	return Create("Frame", {
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Children = children,
	})
end

local function build()
	local title =
		Style.text("Title", "", { LayoutOrder = 1, TextSize = 22, TextColor3 = Theme.Color.GoldSoft })
	Chunky.ink(title, 2)
	local prize = Style.text("Button", "", { LayoutOrder = 2, TextSize = 17 })
	Chunky.ink(prize)
	local yes =
		Button.new({ text = "Play again", variant = "primary", layoutOrder = 1, width = UDim.new(0, 176) })
	local no =
		Button.new({ text = "I'm out", variant = "secondary", layoutOrder = 2, width = UDim.new(0, 130) })
	yes.Activated:Connect(function()
		NetClient.fire("Streak_Cast", true)
	end)
	no.Activated:Connect(function()
		NetClient.fire("Streak_Cast", false)
	end)
	local buttons = row(4, 12, { yes.Instance, no.Instance })
	local people = row(5, 8, {})
	local tally = Style.text("Meta", "", { LayoutOrder = 6 })
	local fill = Create("Frame", {
		BackgroundColor3 = Theme.Color.Gold,
		BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	})
	local card = Create("Frame", {
		Name = "PlayAgain",
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Theme.Color.Panel,
		BackgroundTransparency = 0.06,
		Visible = false,
		ZIndex = 50,
		Children = {
			Style.corner(Theme.Radius.Card),
			Chunky.outline(),
			Chunky.rim(Theme.Color.Gold),
			Style.padding(12, 14),
			Style.list(
				Enum.FillDirection.Vertical,
				8,
				Enum.HorizontalAlignment.Center,
				Enum.VerticalAlignment.Top
			),
			title,
			row(2, 6, { Style.art("chip", 26, { LayoutOrder = 1 }), prize }),
			buttons,
			people,
			tally,
			Create("Frame", {
				Name = "Clock",
				LayoutOrder = 7,
				Size = UDim2.new(1, 0, 0, 3),
				BackgroundColor3 = Theme.Color.Line,
				BorderSizePixel = 0,
				Children = { fill },
			}),
		},
		Parent = Layers.get().Main,
	})
	Layers.applyScale(card)
	ui = {
		card = card,
		title = title,
		prize = prize,
		yes = yes,
		no = no,
		buttons = buttons,
		people = people,
		tally = tally,
		fill = fill,
	}
end

-- A picture for everyone who can vote, with a gold or red edge once they have.
local function paintPeople()
	local here = {}
	for place, voter in state.voters do
		here[voter.id] = true
		local face = faces[voter.id]
		if not face then
			local avatar = Avatar.new({ userId = voter.id, size = PICTURE })
			local edge = Create("UIStroke", {
				Thickness = 3,
				ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
			})
			local holder = Create("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(PICTURE, PICTURE),
				Children = { Style.corner(PICTURE), edge, avatar.Instance },
				Parent = ui.people,
			})
			face = { holder = holder, edge = edge }
			faces[voter.id] = face
		end
		face.holder.LayoutOrder = place
		face.edge.Enabled = voter.vote ~= nil
		face.edge.Color = if voter.vote then Theme.Color.GoldBright else Theme.Color.Danger
	end
	for id, face in faces do
		if not here[id] then
			face.holder:Destroy()
			faces[id] = nil
		end
	end
end

local function paint()
	local mine, canVote, yes, no = nil, false, 0, 0
	for _, voter in state.voters do
		if voter.id == Players.LocalPlayer.UserId then
			mine, canVote = voter.vote, true
		end
		yes += if voter.vote == true then 1 else 0
		no += if voter.vote == false then 1 else 0
	end
	local s = state
	if s.result == nil then
		ui.title.Text = if s.games > 1
			then `{s.games} GAMES IN A ROW! KEEP GOING?`
			else "KEEP THE STREAK GOING?"
		ui.prize.Text = `Next House Prize: {s.prize} chips`
	elseif s.result then
		ui.title.Text = "THE STREAK GOES ON!"
		ui.prize.Text = `House Prize: {s.prize} chips`
	else
		ui.title.Text = "THE STREAK ENDS"
		ui.prize.Text = `The House Prize goes back to {Streak.START} chips`
	end
	ui.buttons.Visible = canVote and s.result == nil
	ui.yes:setText(if mine == true then "You're in!" else "Play again")
	ui.no:setText(if mine == false then "You're out" else "I'm out")
	local waiting = #s.voters - yes - no
	ui.tally.Text = if yes + no == 0
		then (if canVote then "Half of the votes keep it going" else "The table is voting")
		else `{yes} in, {no} out` .. (if waiting > 0 and s.result == nil
			then `, waiting for {waiting}`
			else "")
	paintPeople()
end

local function onVote(new: any)
	if type(new) ~= "table" then
		return
	end
	if not new.active then
		state = nil
		if ui then
			ui.card.Visible = false
		end
		return
	end
	if not ui then
		build()
	end
	local isNew = state == nil
	state = new
	paint()
	if isNew then
		local home = UDim2.new(0.5, 0, 1, -Theme.Space.XL)
		ui.card.Position = home + UDim2.fromOffset(0, RISE)
		ui.card.Visible = true
		TweenService:Create(ui.card, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Position = home }):Play()
	end
end

function PlayAgainPanel.start()
	NetClient.on("Streak_Vote", onVote)
	RunService.RenderStepped:Connect(function()
		if state then
			local gone = (workspace:GetServerTimeNow() - state.at) / Streak.VOTE_TIME
			ui.fill.Size = UDim2.fromScale(if state.result == nil then math.clamp(1 - gone, 0, 1) else 0, 1)
		end
	end)
end

return PlayAgainPanel
