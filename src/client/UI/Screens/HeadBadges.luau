--!nonstrict
-- Mic-off badge floating above a muted player's head in the 3D room
-- (their own Roblox mic mute or a host mute), drawn on this client for everyone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Theme = require(ReplicatedStorage.Shared.Theme)
local Create = require(script.Parent.Parent.Core.Create)
local Style = require(script.Parent.Parent.Core.Style)
local VoiceController = require(script.Parent.Parent.Parent.Controllers.VoiceController)

local HeadBadges = {}

local SIZE = 30
local badges: { [number]: BillboardGui } = {}

local function remove(userId: number)
	local badge = badges[userId]
	if badge then
		badge:Destroy()
		badges[userId] = nil
	end
end

local function update(userId: number)
	local player = Players:GetPlayerByUserId(userId)
	local head = player and player.Character and player.Character:FindFirstChild("Head")
	if not (head and head:IsA("BasePart")) or not VoiceController.isMuted(userId) then
		remove(userId)
		return
	end
	local badge = badges[userId]
	if badge and badge.Adornee == head and badge.Parent then
		return
	end
	remove(userId)
	badges[userId] = Create("BillboardGui", {
		Name = `HR_Muted_{userId}`,
		Adornee = head,
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(SIZE, SIZE),
		StudsOffsetWorldSpace = Vector3.new(0, 2.3, 0),
		MaxDistance = 120,
		ResetOnSpawn = false,
		Children = {
			Create("Frame", {
				BackgroundColor3 = Theme.Color.Base,
				BackgroundTransparency = 0.1,
				Size = UDim2.fromScale(1, 1),
				Children = {
					Style.corner(Theme.Radius.Pill),
					Style.stroke(Theme.Color.Text, 1.5, 0.2),
					Style.icon("mic-off", math.floor(SIZE * 0.6), Theme.Color.Text, {
						AnchorPoint = Vector2.new(0.5, 0.5),
						Position = UDim2.fromScale(0.5, 0.5),
					}),
				},
			}),
		},
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
end

function HeadBadges.start()
	VoiceController.MuteChanged:Connect(update)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			character:WaitForChild("Head", 10)
			update(player.UserId)
		end)
		update(player.UserId)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player)
		remove(player.UserId)
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return HeadBadges
