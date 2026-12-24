--!nonstrict
-- Round headshot of a real Roblox user, loaded with Roblox's thumbnail service.
-- Optional ring (gold = host, purple = selected/you) or, with frame = true, the user's
-- equipped profile frame. While they talk, a halo in their equipped speaking border
-- grows with their loudness. Corner badges: role (top-left) and muted mic (top centre).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Cosmetics = require(ReplicatedStorage.Shared.Config.Cosmetics)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local RoleBadge = require(script.Parent.RoleBadge)
local CosmeticStyle = require(script.Parent.Parent.Core.CosmeticStyle)

export type Ring = "none" | "gold" | "purple" | "voice"

export type Props = {
	userId: number,
	size: number?,
	ring: Ring?,
	role: RoleBadge.Role?,
	muted: boolean?,
	layoutOrder: number?,
	-- Draw the user's equipped profile frame as the ring (profile card, players panel).
	frame: boolean?,
}

export type Avatar = {
	Instance: Frame,
	setUserId: (self: Avatar, userId: number) -> (),
	setRing: (self: Avatar, ring: Ring) -> (),
	setRole: (self: Avatar, role: RoleBadge.Role?) -> (),
	setMuted: (self: Avatar, muted: boolean) -> (),
	setVoiceLevel: (self: Avatar, level: number) -> (),
}

local RING_COLORS: { [string]: Color3 } = {
	none = Theme.Color.PictureEdge,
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

	-- A small light edge, so the picture stands out from a dark room (ayds).
	local thin = if size >= 64 then 2.5 elseif size >= 32 then 1.5 else 1
	local ring = Style.stroke(RING_COLORS.none, thin)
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

	-- Voice border: a green halo behind the picture that grows with how loud the
	-- person is talking and disappears when they're quiet.
	local glow: Frame = Create("Frame", {
		Name = "VoiceGlow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.Color.Success,
		BackgroundTransparency = 1,
		ZIndex = 0,
		Children = { Style.corner(Theme.Radius.Pill) },
	})
	image.ZIndex = 1

	local root: Frame = Create("Frame", {
		Name = "Avatar",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		LayoutOrder = props.layoutOrder or 0,
		Children = { glow, image },
	})
	local maxGlow = math.max(4, math.floor(size * 0.14))

	-- The speaking halo uses the user's equipped speaking border; the ring can show
	-- their profile frame. Both follow the user's choice live.
	local currentUserId = props.userId
	local stopWatching: { () -> () } = {}
	local function watchCosmetics()
		for _, stop in stopWatching do
			stop()
		end
		table.clear(stopWatching)
		table.insert(
			stopWatching,
			CosmeticStyle.watch(currentUserId, "border", function(item)
				CosmeticStyle.paint(glow, item)
			end)
		)
		if props.frame then
			table.insert(
				stopWatching,
				CosmeticStyle.watch(currentUserId, "frame", function(item)
					CosmeticStyle.paint(ring, item)
					local plain = item.id == Cosmetics.DEFAULT.frame
					ring.Thickness = if plain then thin elseif size >= 64 then 4 else 3
				end)
			)
		end
	end
	root.Destroying:Connect(function()
		for _, stop in stopWatching do
			stop()
		end
	end)

	local roleBadge: Frame? = nil
	local muteBadge: Frame? = nil

	local self = { Instance = root } :: Avatar

	function self:setUserId(userId: number)
		image.Image = headshot(userId, size)
		currentUserId = userId
		watchCosmetics()
	end

	function self:setRing(value: Ring)
		if props.frame then
			return -- the profile frame owns the ring
		end
		ring.Color = RING_COLORS[value]
		ring.Thickness = if value == "none" then thin elseif size >= 64 then 3 else 2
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
				-- Top centre of the picture, like the reference.
				BackgroundColor3 = Theme.Color.Base,
				AnchorPoint = Vector2.new(0.5, 0.35),
				Position = UDim2.fromScale(0.5, 0),
				Size = UDim2.fromOffset(badgeSize, badgeSize),
				ZIndex = 3,
				Children = {
					Style.corner(Theme.Radius.Pill),
					Style.stroke(Theme.Color.Text, 1.5, 0.2),
					Style.icon("mic-off", math.floor(badgeSize * 0.62), Theme.Color.Text, {
						ZIndex = 4,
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

	-- level 0..1 (0 = silent)
	function self:setVoiceLevel(level: number)
		if level <= 0.02 then
			glow.BackgroundTransparency = 1
			return
		end
		local grow = 2 + math.floor(level * maxGlow + 0.5)
		glow.Size = UDim2.new(1, grow * 2, 1, grow * 2)
		glow.BackgroundTransparency = 0.45 - 0.35 * level
	end

	self:setRing(props.ring or "none")
	watchCosmetics()
	self:setRole(props.role)
	self:setMuted(props.muted == true)
	return self
end

return Avatar
