--!strict
-- The room's map changes while you're in it (server MapSwitch): a picture of the new map
-- covers the 3D view while it is swapped, with the chat and buttons still on top, and
-- whatever is drawn around the seats is fitted to the new places.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Environments = require(ReplicatedStorage.Shared.Config.Environments)
local Create = require(script.Parent.Parent.UI.Core.Create)
local Style = require(script.Parent.Parent.UI.Core.Style)
local Chunky = require(script.Parent.Parent.UI.Core.Chunky)
local Motion = require(script.Parent.Parent.UI.Core.Motion)
local ChipStacks = require(script.Parent.ChipStacks)
local SeatAuras = require(script.Parent.SeatAuras)
local SeatStyles = require(script.Parent.SeatStyles)

local MapChanger = {}

local SHADE = 0.35 -- how much of the picture shows through

local function makeCover(): (CanvasGroup, ImageLabel, TextLabel)
	local picture: ImageLabel = Create("ImageLabel", {
		Name = "Picture",
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Crop,
		Size = UDim2.fromScale(1, 1),
	})
	local title = Style.text("Title", "", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		TextColor3 = Theme.Color.GoldSoft,
		ZIndex = 3,
		Children = { Chunky.ink() },
	})
	local group: CanvasGroup = Create("CanvasGroup", {
		Name = "Cover",
		BackgroundColor3 = Theme.Color.Base,
		GroupTransparency = 1,
		Visible = false,
		Size = UDim2.fromScale(1, 1),
		Children = {
			picture :: Instance,
			Create("Frame", {
				Name = "Shade",
				BackgroundColor3 = Theme.Color.Base,
				BackgroundTransparency = SHADE,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 2,
			}),
			title,
		},
	})
	Create("ScreenGui", {
		Name = "HR_MapCover",
		DisplayOrder = 10, -- under every other layer (UI/Core/Layers)
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None,
		Children = { group },
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
	return group, picture, title
end

function MapChanger.start(folder: Instance)
	local cover, picture, title = makeCover()

	local function onMoving()
		local id = folder:GetAttribute("MovingTo")
		local env = if type(id) == "string" then Environments.byId[id] else nil
		if env then
			picture.Image = if env.picture ~= 0 then `rbxassetid://{env.picture}` else ""
			title.Text = env.displayName
			cover.Visible = true
			Motion.play(cover, "Fade", { GroupTransparency = 0 })
			return
		end
		local tween = Motion.play(cover, "Fade", { GroupTransparency = 1 })
		if tween then
			tween.Completed:Once(function(state)
				if state == Enum.PlaybackState.Completed then
					cover.Visible = false
				end
			end)
		else
			cover.Visible = false
		end
	end
	folder:GetAttributeChangedSignal("MovingTo"):Connect(onMoving)
	onMoving()

	folder:GetAttributeChangedSignal("EnvironmentId"):Connect(function()
		-- The seats' new chairs arrive with this change, a moment after it at most.
		task.wait(0.5)
		SeatStyles.refit()
		SeatAuras.refit()
		ChipStacks.refit()
	end)
end

return MapChanger
