--!strict
-- Tagged logging. Keeps output searchable: "[HR:Net] ..." etc.

local Log = {}

function Log.info(tag: string, message: string)
	print(`[HR:{tag}] {message}`)
end

function Log.warn(tag: string, message: string)
	warn(`[HR:{tag}] {message}`)
end

return table.freeze(Log)
