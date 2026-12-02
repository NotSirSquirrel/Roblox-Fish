--!strict
-- Minimal signal: Connect / Fire / DisconnectAll. Handlers start immediately,
-- in connection order, each in its own thread (task.spawn). Safe to
-- disconnect while firing.

export type Connection = {
	Connected: boolean,
	Disconnect: (Connection) -> (),
}

export type Signal<T...> = {
	Connect: (Signal<T...>, handler: (T...) -> ()) -> Connection,
	Fire: (Signal<T...>, T...) -> (),
	DisconnectAll: (Signal<T...>) -> (),
}

type Entry = { fn: (...any) -> (), conn: Connection }

local Signal = {}

function Signal.new<T...>(): Signal<T...>
	local entries: { Entry } = {}

	local function connect(_: any, handler: (T...) -> ()): Connection
		local entry: Entry
		local conn: Connection = {
			Connected = true,
			Disconnect = function(c: Connection)
				if not c.Connected then
					return
				end
				c.Connected = false
				local i = table.find(entries, entry)
				if i then
					table.remove(entries, i)
				end
			end,
		}
		entry = { fn = handler :: any, conn = conn }
		table.insert(entries, entry)
		return conn
	end

	local function fire(_: any, ...: T...)
		for _, entry in table.clone(entries) do
			if entry.conn.Connected then
				-- Each handler runs in its own thread: one that yields or errors
				-- cannot delay or break the others (or the code that fired).
				task.spawn(entry.fn, ...)
			end
		end
	end

	local function disconnectAll(_: any)
		for _, entry in table.clone(entries) do
			entry.conn:Disconnect()
		end
	end

	return {
		Connect = connect,
		Fire = fire,
		DisconnectAll = disconnectAll,
	} :: any
end

return Signal
