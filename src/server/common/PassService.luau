--!strict
-- Game passes (Config/Passes), in both places. Roblox keeps who owns them; each server asks
-- when a player joins and nothing about them is saved in the profile. An owner has the
-- pass's Player attribute set to true.
-- In Studio, Pass_Test gives a pass for that test session without buying it.

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Passes = require(ReplicatedStorage.Shared.Config.Passes)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local PassService = {}

-- Fires when a player turns out to own a pass, on joining or by buying it.
PassService.Granted = Signal.new() :: Signal.Signal<Player, Passes.Pass>

local TRIES = 4

local function grant(player: Player, pass: Passes.Pass)
	if player.Parent and player:GetAttribute(pass.attribute) ~= true then
		player:SetAttribute(pass.attribute, true)
		Log.info("Pass", `{player.Name} has {pass.id}`)
		PassService.Granted:Fire(player, pass)
	end
end

local function check(player: Player, pass: Passes.Pass)
	for try = 1, TRIES do
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.passId)
		end)
		if ok then
			if owns then
				grant(player, pass)
			end
			return
		end
		Log.warn("Pass", `checking {pass.id} for {player.Name} failed ({try}/{TRIES}): {owns}`)
		task.wait(2 ^ try)
		if not player.Parent then
			return
		end
	end
end

local function onJoin(player: Player)
	for _, pass in Passes.list do
		if pass.passId > 0 then
			task.spawn(check, player, pass)
		end
	end
end

function PassService.init()
	NetServer.handle("Pass_Test", function(player: Player, id: string): any
		local pass = Passes.get(id)
		if not RunService:IsStudio() or not pass then
			return { ok = false }
		end
		grant(player, pass)
		return { ok = true }
	end)
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(
		function(player: Player, passId: number, purchased: boolean)
			local pass = Passes.byPassId(passId)
			if purchased and pass then
				grant(player, pass)
			end
		end
	)
end

function PassService.start()
	Players.PlayerAdded:Connect(onJoin)
	for _, player in Players:GetPlayers() do
		onJoin(player)
	end
end

return PassService
