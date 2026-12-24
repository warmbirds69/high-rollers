--!nonstrict
-- A player's karma in a small white pill with a gold star, followed live (Player attribute
-- HR_Karma). hideZero = show nothing while they have none (the seat row).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local Chunky = require(script.Parent.Parent.Core.Chunky)

export type Props = { userId: number, hideZero: boolean?, layoutOrder: number? }

local KarmaPill = {}

function KarmaPill.new(props: Props): Frame
	local value = Style.text("Button", "0", { LayoutOrder = 2, TextSize = 14 })
	local pill: Frame = Create("Frame", {
		Name = "Karma",
		BackgroundColor3 = Color3.new(1, 1, 1),
		Size = UDim2.fromOffset(0, 22),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = props.layoutOrder or 0,
		Children = {
			Style.corner(8),
			Chunky.outline(2),
			Chunky.rim(Theme.Color.Gold, 0, 1),
			Style.padding(0, 9, 0, 6),
			Style.list(
				Enum.FillDirection.Horizontal,
				4,
				Enum.HorizontalAlignment.Left,
				Enum.VerticalAlignment.Center
			),
			Style.art("star", 16, { LayoutOrder = 1 }),
			value,
		},
	})
	local player = Players:GetPlayerByUserId(props.userId)
	local function show()
		local karma = player and player:GetAttribute("HR_Karma")
		local n = if type(karma) == "number" then karma else 0
		value.Text = if n < 0 then `−{-n}` else tostring(n)
		value.TextColor3 = if n < 0 then Theme.Color.Danger else Theme.Color.Panel
		pill.Visible = n ~= 0 or not props.hideZero
	end
	if player then
		local connection = player:GetAttributeChangedSignal("HR_Karma"):Connect(show)
		pill.Destroying:Connect(function()
			connection:Disconnect()
		end)
	end
	show()
	return pill
end

return KarmaPill
