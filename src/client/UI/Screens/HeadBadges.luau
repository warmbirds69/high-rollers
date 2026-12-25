--!nonstrict
-- Mic-off badge floating above a muted player's head in the 3D room
-- (their own Roblox mic mute or, in red, a mute by the host or a mod), drawn on this client for everyone.

local Players = game:GetService("Players")

local Create = require(script.Parent.Parent.Core.Create)
local MutedBadge = require(script.Parent.Parent.Components.MutedBadge)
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
	local byStaff = VoiceController.isMutedByStaff(userId)
	if badge and badge.Adornee == head and badge.Parent and badge:GetAttribute("ByStaff") == byStaff then
		return
	end
	remove(userId)
	local new = Create("BillboardGui", {
		Name = `HR_Muted_{userId}`,
		Adornee = head,
		AlwaysOnTop = true,
		Size = UDim2.fromOffset(SIZE, SIZE),
		StudsOffsetWorldSpace = Vector3.new(0, 2.3, 0),
		MaxDistance = 120,
		ResetOnSpawn = false,
		Children = {
			MutedBadge.new(SIZE, byStaff),
		},
	})
	new:SetAttribute("ByStaff", byStaff)
	new.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	badges[userId] = new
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
