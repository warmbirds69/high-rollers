--!strict
-- Tween helper bound to the Theme motion tokens and the player's Reduce Motion setting.
-- With Reduce Motion on, properties are set instantly (no tween objects are created).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Theme = require(ReplicatedStorage.Shared.Theme)

local Motion = {}

local function reduced(): boolean
	local player = Players.LocalPlayer
	return player ~= nil and player:GetAttribute("HR_ReducedMotion") == true
end

Motion.isReduced = reduced

-- Plays a tween using a named motion token. Returns the Tween, or nil if applied instantly.
function Motion.play(instance: Instance, motion: Theme.MotionName, goals: { [string]: any }): Tween?
	if reduced() then
		for key, value in goals do
			(instance :: any)[key] = value
		end
		return nil
	end
	local tween = TweenService:Create(instance, Theme.Motion[motion], goals)
	tween:Play()
	return tween
end

-- Looping tween for spinners and shimmer; with Reduce Motion on, it does nothing.
function Motion.loop(instance: Instance, seconds: number, goals: { [string]: any }): Tween?
	if reduced() then
		return nil
	end
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1)
	local tween = TweenService:Create(instance, info, goals)
	tween:Play()
	return tween
end

return Motion
