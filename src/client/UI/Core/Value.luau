--!strict
-- Observable value for client UI state. Not a source of truth for game rules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

export type Value<T> = {
	get: (self: Value<T>) -> T,
	set: (self: Value<T>, newValue: T) -> (),
	-- Calls handler now and on every change; returns a disconnect function.
	observe: (self: Value<T>, handler: (T) -> ()) -> () -> (),
	Changed: Signal.Signal<T>,
}

local Value = {}

function Value.new<T>(initial: T): Value<T>
	local current = initial
	local changed = Signal.new() :: Signal.Signal<T>
	local self = { Changed = changed } :: Value<T>

	function self:get(): T
		return current
	end

	function self:set(newValue: T)
		if newValue == current then
			return
		end
		current = newValue
		changed:Fire(newValue)
	end

	function self:observe(handler: (T) -> ()): () -> ()
		handler(current)
		local conn = changed:Connect(handler)
		return function()
			conn:Disconnect()
		end
	end

	return self
end

return Value
