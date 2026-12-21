--!nonstrict
-- Round headshot of a real Roblox user, loaded with Roblox's thumbnail service.
-- Optional ring (gold = host, purple = selected/you, voice = speaking) and corner badges:
-- role (top-left) and muted mic (top-right), matching the seat bar in the references.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local RoleBadge = require(script.Parent.RoleBadge)

export type Ring = "none" | "gold" | "purple" | "voice"

export type Props = {
	userId: number,
	size: number?,
	ring: Ring?,
	role: RoleBadge.Role?,
	muted: boolean?,
	layoutOrder: number?,
}

export type Avatar = {
	Instance: Frame,
	setUserId: (self: Avatar, userId: number) -> (),
	setRing: (self: Avatar, ring: Ring) -> (),
	setRole: (self: Avatar, role: RoleBadge.Role?) -> (),
	setMuted: (self: Avatar, muted: boolean) -> (),
}

local RING_COLORS: { [string]: Color3 } = {
	none = Theme.Color.Line,
	gold = Theme.Color.Gold,
	purple = Theme.Color.Purple,
	voice = Theme.Color.Success,
}

local function headshot(userId: number, size: number): string
	-- Roblox serves 48, 60, 150, 352 and 420 px headshots; pick the smallest that is sharp.
	local px = if size <= 48 then 48 elseif size <= 60 then 60 elseif size <= 150 then 150 else 352
	return `rbxthumb://type=AvatarHeadShot&id={userId}&w={px}&h={px}`
end

local Avatar = {}

function Avatar.new(props: Props): Avatar
	local size = props.size or 48
	local badgeSize = math.max(16, math.floor(size * 0.34))

	local ring = Style.stroke(RING_COLORS.none, if size >= 64 then 3 else 2)
	local image: ImageLabel = Create("ImageLabel", {
		Name = "Headshot",
		BackgroundColor3 = Theme.Color.CardRaised,
		Size = UDim2.fromScale(1, 1),
		Image = headshot(props.userId, size),
		ScaleType = Enum.ScaleType.Crop,
		Children = {
			Style.corner(Theme.Radius.Pill),
			ring,
		},
	})

	local root: Frame = Create("Frame", {
		Name = "Avatar",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = props.layoutOrder or 0,
		Children = { image },
	})

	local roleBadge: Frame? = nil
	local muteBadge: Frame? = nil

	local self = { Instance = root } :: Avatar

	function self:setUserId(userId: number)
		image.Image = headshot(userId, size)
	end

	function self:setRing(value: Ring)
		ring.Color = RING_COLORS[value]
		ring.Thickness = if value == "none" then 1 elseif size >= 64 then 3 else 2
	end

	function self:setRole(role: RoleBadge.Role?)
		if roleBadge then
			roleBadge:Destroy()
			roleBadge = nil
		end
		if role then
			local badge = RoleBadge.new(role, badgeSize)
			badge.AnchorPoint = Vector2.new(0.15, 0.15)
			badge.Position = UDim2.fromScale(0, 0)
			badge.ZIndex = 2
			badge.Parent = root
			roleBadge = badge
		end
	end

	function self:setMuted(muted: boolean)
		if muted and not muteBadge then
			muteBadge = Create("Frame", {
				Name = "Muted",
				BackgroundColor3 = Theme.Color.Panel,
				AnchorPoint = Vector2.new(0.85, 0.15),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(badgeSize, badgeSize),
				ZIndex = 2,
				Children = {
					Style.corner(Theme.Radius.Pill),
					Style.stroke(Theme.Color.Line, 1),
					Style.icon("mic-off", math.floor(badgeSize * 0.6), Theme.Color.TextMuted, {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					}),
				},
				Parent = root,
			})
		elseif not muted and muteBadge then
			muteBadge:Destroy()
			muteBadge = nil
		end
	end

	self:setRing(props.ring or "none")
	self:setRole(props.role)
	self:setMuted(props.muted == true)
	return self
end

return Avatar
