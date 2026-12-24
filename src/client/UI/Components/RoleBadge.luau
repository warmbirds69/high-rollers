--!nonstrict
-- Round role marker that sits on avatars and next to names.
--   Host    gold crown
--   CoHost  purple shield

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)

export type Role = "Host" | "CoHost"

local ROLES: { [Role]: { icon: string, fill: Color3, tint: Color3 } } = {
	Host = { icon = "crown", fill = Theme.Color.Gold, tint = Theme.Color.TextOnGold },
	CoHost = { icon = "shield", fill = Theme.Color.Purple, tint = Color3.new(1, 1, 1) },
}

local RoleBadge = {}

function RoleBadge.new(role: Role, size: number?): Frame
	local s = size or 22
	local spec = ROLES[role]
	return Create("Frame", {
		Name = `RoleBadge_{role}`,
		BackgroundColor3 = spec.fill,
		Size = UDim2.fromOffset(s, s),
		Children = {
			Style.corner(Theme.Radius.Pill),
			Style.stroke(Theme.Color.PictureEdge, 1.5),
			Style.icon(spec.icon, math.floor(s * 0.6), spec.tint, {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
			}),
		},
	})
end

return RoleBadge
