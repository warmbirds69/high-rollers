--!strict
-- Every remote in HIGH ROLLERS is declared here, once.
-- Client-to-server remotes must declare argument validators and a rate limit.
-- Nothing else in the codebase creates RemoteEvents or RemoteFunctions.

local Validate = require(script.Parent.Parent.Util.Validate)
local Limits = require(script.Parent.Parent.Config.Limits)
local Activities = require(script.Parent.Parent.Config.Activities)
local HostActions = require(script.Parent.Parent.Room.HostActions)

-- A player's UserId. Studio test players (Clients and Servers) have negative ids
-- (-1, -2, ...), so negatives must pass; the server checks the player is here.
local USER_ID = Validate.number({ min = -1e9, max = 1e15, integer = true })

local ActivityIds: { any } = {}
for id in Activities.byId do
	table.insert(ActivityIds, id)
end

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
				followSpeakers = Validate.boolean(),
			}),
		},
		rate = { capacity = 5, refillPerSecond = 1 },
	},

	-- Equip an earned cosmetic (Config/Cosmetics). Returns { ok, message? }.
	Cosmetics_Equip = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				kind = Validate.oneOf({ "border", "frame", "title" }),
				id = Validate.string({ maxLength = 40 }),
			}),
		},
		rate = { capacity = 8, refillPerSecond = 2 },
	},

	-- Table Chips shop (room servers). Buy: { ok, message? }. keepsake = keep it for good.
	Shop_Buy = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				itemId = Validate.string({ maxLength = 40 }),
				keepsake = Validate.boolean(),
			}),
		},
		rate = { capacity = 6, refillPerSecond = 1 },
	},

	-- Wear an owned shop item, or take one off (itemId = ""). { ok, message? }
	Shop_Equip = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				category = Validate.string({ maxLength = 20 }),
				itemId = Validate.string({ maxLength = 40 }),
			}),
		},
		rate = { capacity = 8, refillPerSecond = 2 },
	},

	-- Play one of your emote plays (left rail). { ok, message? }
	Shop_Use = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				itemId = Validate.string({ maxLength = 40 }),
			}),
		},
		rate = { capacity = 6, refillPerSecond = 2 },
	},

	-- Take a gulp of the drink in your hand (free; played for everyone as Shop_Effect "sip").
	Shop_Sip = {
		kind = "Event",
		from = "Client",
		args = {},
		rate = { capacity = 2, refillPerSecond = 0.5 },
	},

	-- Raise your drink to the room (Q; free; played for everyone as Shop_Effect "toast").
	Shop_Toast = {
		kind = "Event",
		from = "Client",
		args = {},
		rate = { capacity = 2, refillPerSecond = 0.5 },
	},

	-- Everyone: play a one-off shop effect (userId, itemId).
	Shop_Effect = {
		kind = "Event",
		from = "Server",
	},

	-- Club economy (M10). Open today's Daily Vault: { ok, message?, credits?, day? }.
	Economy_ClaimVault = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 3, refillPerSecond = 0.5 },
	},

	-- To one player: a Credits / level notice (text).
	Economy_Notice = {
		kind = "Event",
		from = "Server",
	},

	-- Called Bluff (room table game). Start: anyone seated at the table. Act: raise or call.
	Bluff_Start = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 3, refillPerSecond = 0.3 },
	},
	Bluff_Act = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				kind = Validate.oneOf({ "raise", "call" }),
				count = Validate.optional(Validate.number({ min = 1, max = 64, integer = true })),
				rank = Validate.optional(Validate.number({ min = 1, max = 4, integer = true })),
			}),
		},
		rate = { capacity = 6, refillPerSecond = 2 },
	},
	-- Tag out (an AI player keeps your spot; you go to the audience) or tag in (take
	-- over an AI player's spot and seat mid-match).
	Bluff_TagOut = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 2, refillPerSecond = 0.2 },
	},
	Bluff_TagIn = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 3, refillPerSecond = 0.3 },
	},
	-- To each player: the table as they may see it (their own hand only).
	Bluff_State = {
		kind = "Event",
		from = "Server",
	},
	-- Everyone: all hands shown after a call.
	Bluff_Reveal = {
		kind = "Event",
		from = "Server",
	},

	-- Hot Streak (Shared/Games/HotStreak) at the room's table.
	Streak_Start = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 3, refillPerSecond = 0.3 },
	},
	Streak_Act = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				kind = Validate.oneOf({ "play", "draw" }),
				cards = Validate.optional(
					Validate.array(Validate.number({ min = 2, max = 74, integer = true }), 4)
				),
				suit = Validate.optional(Validate.number({ min = 0, max = 3, integer = true })),
				turn = Validate.number({ min = 0, max = 1e9, integer = true }),
			}),
		},
		rate = { capacity = 6, refillPerSecond = 2 },
	},
	-- Put chips on a card in your hand: the server rolls its modifier.
	Streak_Forge = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				card = Validate.number({ min = 2, max = 74, integer = true }),
				chips = Validate.number({ min = 1, max = 99, integer = true }),
			}),
		},
		rate = { capacity = 3, refillPerSecond = 0.5 },
	},
	-- Everyone: someone forged a card (who, which modifier, how many chips).
	Streak_Forged = {
		kind = "Event",
		from = "Server",
	},
	Streak_TagOut = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 2, refillPerSecond = 0.2 },
	},
	Streak_TagIn = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 3, refillPerSecond = 0.3 },
	},
	-- To each player: the table as they may see it (their own hand only).
	Streak_State = {
		kind = "Event",
		from = "Server",
	},
	-- Everyone: one play or draw, with its score, chips and streak (for the show).
	Streak_Played = {
		kind = "Event",
		from = "Server",
	},

	-- Everyone: a purchase line for the chat ("aydenfart wears the Gold Nameplate").
	Shop_Announce = {
		kind = "Event",
		from = "Server",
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

	-- Lounge: create a room. Returns { ok = true } (the teleport follows) or
	-- { ok = false, message = string }. nil means the request was dropped (too fast).
	Room_Create = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				name = Validate.string({
					minLength = Limits.Room.NameMinLength,
					maxLength = Limits.Room.TopicMaxLength,
				}),
				private = Validate.boolean(),
			}),
		},
		rate = { capacity = 2, refillPerSecond = 0.1 },
	},

	-- Lounge: join a room by its 6-character code. Same result shape as Room_Create.
	Room_JoinByCode = {
		kind = "Function",
		from = "Client",
		args = { Validate.string({ minLength = 1, maxLength = 12 }) },
		rate = { capacity = 5, refillPerSecond = 0.5 },
	},

	-- Lounge browser: live room and player counts per game.
	-- Returns { ok, games = { { activityId, rooms, players } }, message? }.
	Room_Games = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 4, refillPerSecond = 0.5 },
	},

	-- Lounge browser: public rooms of one game, busiest first.
	-- Returns { ok, rooms = { RoomIndex.Entry }, message? }.
	Room_List = {
		kind = "Function",
		from = "Client",
		args = { Validate.oneOf(ActivityIds) },
		rate = { capacity = 6, refillPerSecond = 0.5 },
	},

	-- Lounge browser: join a listed (public) room by its id. Same result as Room_Create.
	Room_Join = {
		kind = "Function",
		from = "Client",
		args = { Validate.string({ minLength = 1, maxLength = 64 }) },
		rate = { capacity = 3, refillPerSecond = 0.5 },
	},

	-- Room: go back to the Lounge.
	Room_Leave = {
		kind = "Event",
		from = "Client",
		args = {},
		rate = { capacity = 2, refillPerSecond = 0.2 },
	},

	-- Server tells a player a teleport they asked for failed, with a readable message.
	Teleport_Failed = {
		kind = "Event",
		from = "Server",
	},

	-- Profile card for a player in this server.
	-- Returns { ok = true, profile = ProfileSchema.Summary } or { ok = false, message }.
	Profile_Get = {
		kind = "Function",
		from = "Client",
		args = { USER_ID },
		rate = { capacity = 6, refillPerSecond = 1 },
	},

	-- The player's own Roblox mic mute changed (their client is the only one that
	-- knows). The server shows it to everyone as the Player attribute HR_MicMuted.
	Voice_MicState = {
		kind = "Event",
		from = "Client",
		args = { Validate.boolean() },
		rate = { capacity = 6, refillPerSecond = 2 },
	},

	-- Room: how loud the player's OWN mic is right now (0 = stopped talking), sent
	-- by their client a few times a second while they talk. Feeds the shared camera.
	Voice_Speaking = {
		kind = "Event",
		from = "Client",
		args = { Validate.number({ min = 0, max = 1 }) },
		rate = { capacity = 10, refillPerSecond = 5 },
	},

	-- Room host tools. Returns { ok = true } or { ok = false, message }.
	Host_Action = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				action = Validate.oneOf(HostActions.ALL :: { any }),
				userId = USER_ID,
				seat = Validate.optional(
					Validate.number({ min = 1, max = Limits.Room.TableSeats, integer = true })
				),
			}),
		},
		rate = { capacity = 6, refillPerSecond = 1 },
	},

	-- Tells a player the host changed something for them (text for a toast).
	Moderation_Notice = {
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
