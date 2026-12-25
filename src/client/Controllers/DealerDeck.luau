--!strict
-- The dealer's deck of cards for a table game: it lies on the rail in front of him, and rides
-- in his hands in two halves while he shuffles (DealerController's "shuffle").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local RoomThemes = require(ReplicatedStorage.Shared.Config.RoomThemes)
local PlayingCard = require(script.Parent.Parent.UI.Components.PlayingCard)
local Dealer = require(script.Parent.DealerController)
local Sfx = require(script.Parent.Sfx)

local DealerDeck = {}

local SIZE = Vector3.new(0.5, 0.11, 0.7) -- half a deck

export type Deck = {
	hand: (self: Deck) -> Vector3, -- where the next card comes from
	shuffle: (self: Deck, at: number) -> (), -- server time
	destroy: (self: Deck) -> (),
}

local function piece(name: string, height: number, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = Vector3.new(SIZE.X, height, SIZE.Z)
	part.Color = RoomThemes.current().cards.back
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(100, 140)
	gui.LightInfluence = 0.6
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromScale(1, 1)
	holder.BorderSizePixel = 0
	holder.Parent = gui
	PlayingCard.back(holder)
	gui.Parent = part
	part.Parent = parent
	return part
end

-- On the rail in front of him.
local function findSpot(root: BasePart, folder: Instance): CFrame
	local look = (root.CFrame.LookVector * Vector3.new(1, 0, 1)).Unit
	local ahead = root.Position + look * 1.45
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { folder }
	local model = Dealer.model()
	if model then
		table.insert(ignore, model)
	end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(ahead + Vector3.new(0, 1, 0), Vector3.new(0, -6, 0), params)
	local y = if hit then hit.Position.Y else ahead.Y - 1
	local at = Vector3.new(ahead.X, y + SIZE.Y / 2, ahead.Z)
	return CFrame.lookAt(at, at + look)
end

-- nil while the dealer isn't there yet.
function DealerDeck.new(folder: Instance): Deck?
	local root = Dealer.root()
	if not root then
		return nil
	end
	local spot = findSpot(root, folder)
	local left, right = piece("DeckLeft", SIZE.Y, folder), piece("DeckRight", SIZE.Y, folder)
	local onTop = CFrame.new(0, SIZE.Y, 0)
	left.CFrame, right.CFrame = spot, spot * onTop
	local running: RBXScriptConnection? = nil

	local self = {} :: Deck

	function self:hand(): Vector3
		local hand = Dealer.hand("Right")
		return if hand then hand.Position else spot.Position
	end

	local function rest()
		if running then
			running:Disconnect()
			running = nil
		end
		left.CFrame, right.CFrame = spot, spot * onTop
	end

	-- Cards spray from both halves into the middle.
	local function riffle(from: { BasePart })
		local middle = (from[1].Position + from[2].Position) / 2 - Vector3.new(0, 0.1, 0)
		Sfx.play("cardShuffle", { at = middle })
		for j = 1, 6 do
			local card = piece("Riffle", 0.02, folder)
			card.CFrame = CFrame.new(from[j % 2 + 1].Position) * spot.Rotation
			TweenService:Create(
				card,
				TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, j * 0.025),
				{ CFrame = CFrame.new(middle) * spot.Rotation }
			):Play()
			task.delay(0.3 + j * 0.025, function()
				card:Destroy()
			end)
		end
	end

	function self:shuffle(at: number)
		rest()
		Dealer.perform("shuffle", at)
		local keys = Dealer.SHUFFLE_KEYS
		local riffled = 0
		running = RunService.RenderStepped:Connect(function()
			local t = workspace:GetServerTimeNow() - at
			local l, r = Dealer.hand("Left"), Dealer.hand("Right")
			if t > keys.down or not (l and r) then
				rest()
				return
			elseif t < keys.lift then
				return
			end
			local below = Vector3.new(0, 0.12, 0)
			left.CFrame = CFrame.new(l.Position - below) * spot.Rotation * CFrame.Angles(0, 0, math.rad(-14))
			right.CFrame = CFrame.new(r.Position - below) * spot.Rotation * CFrame.Angles(0, 0, math.rad(14))
			local due = keys.riffles[riffled + 1]
			if due and t >= due + 0.2 then
				riffled += 1
				riffle({ l, r })
			end
		end)
	end

	function self:destroy()
		rest()
		left:Destroy()
		right:Destroy()
	end

	return self
end

return DealerDeck
