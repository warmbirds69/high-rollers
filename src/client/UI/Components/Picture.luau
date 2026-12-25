--!nonstrict
-- A picture a player posted (asset id of an Image or Decal), in a rounded square. The shape
-- of the picture is kept; "Loading…" shows until Roblox has sent it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local PictureRules = require(ReplicatedStorage.Shared.Social.PictureRules)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)

local Picture = {}

function Picture.new(id: number, size: number, props: { [string]: any }?): Frame
	local loading = Style.text("Meta", "Loading…", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Visible = size >= 100,
	})
	local image = Create("ImageLabel", {
		Name = "Image",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		Image = PictureRules.thumb(id, size <= 100),
		ScaleType = Enum.ScaleType.Fit,
		Children = { Style.corner(Theme.Radius.Control) },
	})
	local function check()
		if image.IsLoaded then
			loading.Visible = false
		end
	end
	image:GetPropertyChangedSignal("IsLoaded"):Connect(check)
	check()
	local root = Create("Frame", {
		Name = "Picture",
		BackgroundColor3 = Theme.Color.CardRaised,
		Size = UDim2.fromOffset(size, size),
		Children = {
			Style.corner(Theme.Radius.Control),
			Style.stroke(Theme.Color.Line),
			loading,
			image,
		},
	})
	for key, value in (props or {}) :: any do
		root[key] = value
	end
	return root
end

return Picture
