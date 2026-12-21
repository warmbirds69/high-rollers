--!strict
-- Minimal typed signal. Handlers run synchronously in connection order.
-- A handler that errors does not stop the other handlers (the error is reported).

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	Once: (self: Signal<T...>, handler: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
	DisconnectAll: (self: Signal<T...>) -> (),
}

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local handlers: { { fn: (T...) -> (), conn: Connection } } = {}

	local self = {} :: Signal<T...>

	function self:Connect(handler: (T...) -> ()): Connection
		local entry
		local conn = {
			Connected = true,
		} :: Connection
		function conn:Disconnect()
			if not conn.Connected then
				return
			end
			conn.Connected = false
			local index = table.find(handlers, entry)
			if index then
				table.remove(handlers, index)
			end
		end
		entry = { fn = handler, conn = conn }
		table.insert(handlers, entry)
		return conn
	end

	function self:Once(handler: (T...) -> ()): Connection
		local conn: Connection
		conn = self:Connect(function(...: T...)
			conn:Disconnect()
			handler(...)
		end)
		return conn
	end

	function self:Fire(...: T...)
		-- Copy so handlers can disconnect while firing.
		local snapshot = table.clone(handlers)
		for _, entry in snapshot do
			if entry.conn.Connected then
				local ok: boolean, err: any = pcall(entry.fn :: any, ...)
				if not ok then
					warn("[Signal] handler error: " .. tostring(err))
				end
			end
		end
	end

	function self:DisconnectAll()
		for _, entry in table.clone(handlers) do
			entry.conn:Disconnect()
		end
	end

	return self
end

return Signal
