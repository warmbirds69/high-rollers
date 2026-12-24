--!nonstrict
-- One player in the list down the left, the same in every table game: a coloured bar, the
-- name, a small note and a number, with your own row in purple with a white edge. The name
-- turns green while that player talks, because the pictures at the bottom are hidden then.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

local PlayerRow = {}

PlayerRow.HEIGHT = 28
PlayerRow.WIDTH = 206
PlayerRow.GAP = 4

export type Look = {
	own: boolean?, -- this player's own row
	faded: boolean?, -- out of it
	tappable: boolean?,
	mark: Color3?, -- an edge that calls the row out
}

-- `scoreWidth` is for lists whose number is a longer text (the note then gets less room).
function PlayerRow.new(parent: Instance, scoreWidth: number?)
	local wide = scoreWidth or 46
	local function text(kind: Style.TextKind, props)
		props.AutomaticSize = Enum.AutomaticSize.None
		props.TextTruncate = Enum.TextTruncate.AtEnd
		props.Children = { Chunky.ink(nil) }
		return Style.text(kind, "", props)
	end
	local lamp = Create("Frame", {
		Size = UDim2.new(0, 5, 1, -10),
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 6, 0.5, 0),
		BorderSizePixel = 0,
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	local who = text("Button", {
		Position = UDim2.fromOffset(18, 0),
		Size = UDim2.new(1, -130, 1, 0),
		TextSize = 14,
	})
	local note = text("Label", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -wide - 8, 0, 0),
		Size = UDim2.new(0, 102 - wide, 1, 0),
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local score = text("Button", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 0),
		Size = UDim2.new(0, wide, 1, 0),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local edge = Create(
		"UIStroke",
		{ Thickness = 2.5, Enabled = false, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }
	)
	local button = Create("TextButton", {
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.new(1, 0, 0, PlayerRow.HEIGHT),
		BackgroundColor3 = Theme.Color.Panel,
		Children = { Style.corner(8), lamp, who, note, score, edge },
		Parent = parent,
	})

	local row = { button = button, lamp = lamp, who = who, note = note, score = score, edge = edge }
	local userId: number? = nil
	local function paintVoice()
		local talking = userId ~= nil and VoiceController.isSpeaking(userId)
		who.TextColor3 = if talking then Theme.Color.Success else Theme.Color.Text
	end
	local connection = VoiceController.SpeakingChanged:Connect(function(id)
		if id == userId then
			paintVoice()
		end
	end)
	button.Destroying:Once(function()
		connection:Disconnect()
	end)

	-- Whose row it is. A leaver's row passes to the AI player who takes over.
	function row.setPlayer(id: number)
		if userId ~= id then
			userId = id
			paintVoice()
		end
	end

	function row.look(look: Look)
		local own, faded, tappable = look.own, look.faded, look.tappable
		button.BackgroundColor3 = if own
			then Theme.Color.PurpleBright
			elseif tappable then Theme.Color.Purple
			else Theme.Color.Panel
		button.BackgroundTransparency = if own then (if faded then 0.35 else 0) elseif faded then 0.5 else 0.15
		who.TextTransparency = if faded then 0.35 else 0
		edge.Enabled = own or tappable or look.mark ~= nil or false
		edge.Color = look.mark or (if own then Color3.new(1, 1, 1) else Theme.Color.PurpleSoft)
	end

	return row
end

return PlayerRow
