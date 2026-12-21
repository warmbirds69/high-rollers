--!strict
-- Every remote in HIGH ROLLERS is declared here, once.
-- Client-to-server remotes must declare argument validators and a rate limit.
-- Nothing else in the codebase creates RemoteEvents or RemoteFunctions.

local Validate = require(script.Parent.Parent.Util.Validate)
local Limits = require(script.Parent.Parent.Config.Limits)

export type RateSpec = { capacity: number, refillPerSecond: number }

export type Definition = {
	kind: "Event" | "Function",
	from: "Client" | "Server",
	args: { Validate.Validator }?,
	rate: RateSpec?,
	studioOnly: boolean?,
}

local Definitions: { [string]: Definition } = {
	-- Player changes their UI preferences. Server validates, stores and echoes them.
	Settings_Update = {
		kind = "Event",
		from = "Client",
		args = {
			Validate.struct({
				uiScale = Validate.oneOf(Limits.Settings.UiScaleOptions :: { any }),
				reducedMotion = Validate.boolean(),
			}),
		},
		rate = { capacity = 5, refillPerSecond = 1 },
	},

	-- Server confirms the settings it accepted (the client applies only these).
	Settings_Changed = {
		kind = "Event",
		from = "Server",
	},

	-- Player asks to move: to a specific table seat or audience spot, or (index omitted)
	-- to any free one. The server decides; players never seat themselves.
	Seat_Request = {
		kind = "Event",
		from = "Client",
		args = {
			Validate.struct({
				kind = Validate.oneOf({ "table", "audience" }),
				index = Validate.optional(Validate.number({
					min = 1,
					max = math.max(Limits.Room.TableSeats, Limits.Room.AudienceSpots),
					integer = true,
				})),
			}),
		},
		rate = { capacity = 3, refillPerSecond = 1 },
	},

	-- Server tells the player why a move was refused ("Taken", "HostOnly", "Full", ...).
	Seat_Refused = {
		kind = "Event",
		from = "Server",
	},

	-- Studio only: tells the offending client that a request was dropped,
	-- so remote safety can be tested from the UI Gallery.
	Debug_Violation = {
		kind = "Event",
		from = "Server",
		studioOnly = true,
	},
}

-- Fail fast if a client remote is declared without protection.
for name, def in Definitions do
	if def.from == "Client" then
		assert(def.args ~= nil, `remote {name} must declare argument validators`)
		assert(def.rate ~= nil, `remote {name} must declare a rate limit`)
	end
end

return table.freeze(Definitions)
