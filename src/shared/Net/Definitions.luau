--!strict
-- Every remote in HIGH ROLLERS is declared here, once.
-- Client-to-server remotes must declare argument validators and a rate limit.
-- Nothing else in the codebase creates RemoteEvents or RemoteFunctions.

local Validate = require(script.Parent.Parent.Util.Validate)
local Limits = require(script.Parent.Parent.Config.Limits)
local Environments = require(script.Parent.Parent.Config.Environments)
local Games = require(script.Parent.Parent.Config.Games)
local FinalCard = require(script.Parent.Parent.Games.FinalCard)
local HandsOff = require(script.Parent.Parent.Games.HandsOff)
local HostActions = require(script.Parent.Parent.Room.HostActions)
local BoardRules = require(script.Parent.Parent.Social.BoardRules)
local PictureRules = require(script.Parent.Parent.Social.PictureRules)
local ReplyRules = require(script.Parent.Parent.Social.ReplyRules)

-- A player's UserId. Studio test players (Clients and Servers) have negative ids
-- (-1, -2, ...), so negatives must pass; the server checks the player is here.
local USER_ID = Validate.number({ min = -1e9, max = 1e15, integer = true })

local PICTURE_ID = Validate.number({ min = 1, max = PictureRules.MAX_ID, integer = true })

local BadgeIds: { any } = {}
for _, badge in BoardRules.BADGES do
	table.insert(BadgeIds, badge.id)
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
				roomSound = Validate.boolean(),
				potatoMode = Validate.boolean(),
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

	-- Buy a border, frame or title with Credits (Config/Cosmetics id). { ok, message? }
	Cosmetics_Buy = {
		kind = "Function",
		from = "Client",
		args = { Validate.string({ maxLength = 40 }) },
		rate = { capacity = 6, refillPerSecond = 1 },
	},

	-- Studio only: have a game pass (Config/Passes id) for this test without buying it.
	Pass_Test = {
		kind = "Function",
		from = "Client",
		args = { Validate.string({ maxLength = 20 }) },
		rate = { capacity = 4, refillPerSecond = 1 },
	},

	-- Table Chips shop (room servers). Buy: { ok, message? }.
	Shop_Buy = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				itemId = Validate.string({ maxLength = 40 }),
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

	-- Play an emote from the Emote Wheel. { ok, message? }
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

	-- Buy everyone at the table a drink. { ok, message? }
	Shop_Round = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				itemId = Validate.string({ maxLength = 40 }),
			}),
		},
		rate = { capacity = 4, refillPerSecond = 1 },
	},

	-- Everyone: a round is poured (buyer's name, itemId, server time it starts).
	Shop_RoundPoured = {
		kind = "Event",
		from = "Server",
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

	-- The game picker: start a table game (host and mods) with this many bots at most (the
	-- server only fills free seats). Returns { ok, message? }.
	Game_Start = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.oneOf(Games.ids :: { any }),
			Validate.number({ min = 0, max = 32, integer = true }),
		},
		rate = { capacity = 4, refillPerSecond = 0.5 },
	},

	-- Leave the game you're playing at the table, whichever it is, and stay in your seat.
	-- An AI player plays your spot on. Returns { ok, message? }.
	Game_Leave = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 3, refillPerSecond = 0.5 },
	},

	-- Hands Off. State: the whole match (everyone sees the same; other people's picks are only
	-- in it once all of them are shown). Pick: which pick this is for, and which pile.
	Grab_State = {
		kind = "Event",
		from = "Server",
	},
	Grab_Pick = {
		kind = "Event",
		from = "Client",
		args = {
			Validate.number({ min = 1, max = 9999, integer = true }),
			Validate.number({ min = 1, max = HandsOff.MAX_PILES, integer = true }),
		},
		rate = { capacity = 4, refillPerSecond = 1 },
	},

	-- Dealer's Run. State: the whole match (everyone sees the same; other people's picks are
	-- only in it once all of them are shown). Pick: which pick this is for, and true to leave.
	Run_State = {
		kind = "Event",
		from = "Server",
	},
	Run_Pick = {
		kind = "Event",
		from = "Client",
		args = {
			Validate.number({ min = 1, max = 9999, integer = true }),
			Validate.boolean(),
		},
		rate = { capacity = 4, refillPerSecond = 1 },
	},

	-- Meltdown. The same as Dealer's Run: true to leave.
	Melt_State = {
		kind = "Event",
		from = "Server",
	},
	Melt_Pick = {
		kind = "Event",
		from = "Client",
		args = {
			Validate.number({ min = 1, max = 9999, integer = true }),
			Validate.boolean(),
		},
		rate = { capacity = 4, refillPerSecond = 1 },
	},

	-- Don't Get the Joker. State: the match, with your own cards in `mine`. Act: which turn this
	-- is for, what you do, and which card or player it is about (1 for a shuffle).
	Joker_State = {
		kind = "Event",
		from = "Server",
	},
	Joker_Act = {
		kind = "Event",
		from = "Client",
		args = {
			Validate.number({ min = 1, max = 9999, integer = true }),
			Validate.oneOf({ "pull", "reach", "lift", "mix", "point" }),
			Validate.number({ min = 1, max = 9, integer = true }),
		},
		rate = { capacity = 10, refillPerSecond = 5 },
	},

	-- The Final Card, which ends any table game that stays tied. State: the match, with the
	-- numbers on the cards only once everyone has one. Grab: which pick this is for, and which
	-- card.
	Final_State = {
		kind = "Event",
		from = "Server",
	},
	Final_Grab = {
		kind = "Event",
		from = "Client",
		args = {
			Validate.number({ min = 1, max = 9999, integer = true }),
			Validate.number({ min = 1, max = FinalCard.TOP, integer = true }),
		},
		rate = { capacity = 8, refillPerSecond = 3 }, -- someone else may be faster
	},

	-- The vote on playing again after a match. Vote: who votes and what for, until when, and
	-- the House Prize of the next match. Cast: true = play again. Golden: a match with a much
	-- bigger House Prize begins with its show.
	Streak_Vote = {
		kind = "Event",
		from = "Server",
	},
	Streak_Cast = {
		kind = "Event",
		from = "Client",
		args = { Validate.boolean() },
		rate = { capacity = 6, refillPerSecond = 2 },
	},
	Streak_Golden = {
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
	-- to any free one. quick = the Quick seat button: any open table seat but their own.
	-- Only the host and mods may; everyone else raises a hand (Hand_Raise).
	Seat_Request = {
		kind = "Event",
		from = "Client",
		args = {
			Validate.struct({
				kind = Validate.oneOf({ "table", "audience" }),
				quick = Validate.optional(Validate.boolean()),
				index = Validate.optional(Validate.number({
					min = 1,
					max = math.max(Limits.Room.TableSeats, Limits.Room.AudienceSpots),
					integer = true,
				})),
			}),
		},
		rate = { capacity = 3, refillPerSecond = 1 },
	},

	-- Audience: put my hand up (true) or down (false) to ask for a seat.
	Hand_Raise = {
		kind = "Event",
		from = "Client",
		args = { Validate.boolean() },
		rate = { capacity = 4, refillPerSecond = 0.5 },
	},

	-- Server tells the player why a move was refused ("Taken", "HostOnly", "Full", ...).
	Seat_Refused = {
		kind = "Event",
		from = "Server",
	},

	-- Create a room, from the menu or another room. Returns { ok = true } (the teleport follows) or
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
				environmentId = Validate.oneOf(Environments.order :: { any }),
			}),
		},
		rate = { capacity = 2, refillPerSecond = 0.1 },
	},

	-- Host and mods: change the room's map (Config/Environments id). Waits for a running game.
	-- { ok, message? }
	Room_SetMap = {
		kind = "Function",
		from = "Client",
		args = { Validate.oneOf(Environments.order :: { any }) },
		rate = { capacity = 4, refillPerSecond = 0.2 },
	},

	-- Host: change the room's name, who can find it, or whether pictures can be posted in its
	-- chat. { ok, message? }
	Room_Edit = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				name = Validate.optional(Validate.string({
					minLength = Limits.Room.NameMinLength,
					maxLength = Limits.Room.TopicMaxLength,
				})),
				private = Validate.optional(Validate.boolean()),
				pictures = Validate.optional(Validate.boolean()),
			}),
		},
		rate = { capacity = 4, refillPerSecond = 0.2 },
	},

	-- Join a room by its 6-character code. Same result shape as Room_Create.
	Room_JoinByCode = {
		kind = "Function",
		from = "Client",
		args = { Validate.string({ minLength = 1, maxLength = 12 }) },
		rate = { capacity = 5, refillPerSecond = 0.5 },
	},

	-- Server list: every public room, busiest first.
	-- Returns { ok, rooms = { RoomIndex.Entry }, currentRoomId, message? }.
	Room_List = {
		kind = "Function",
		from = "Client",
		args = {},
		rate = { capacity = 6, refillPerSecond = 0.5 },
	},

	-- Server list: join a listed (public) room by its id. Same result as Room_Create.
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

	-- Karma, comments and bio of a player in this server (Shared/Social/BoardRules).
	-- { ok, message?, board: Summary, latest: CommentView?, mine: CommentView?, blocked, wait }
	Board_Get = {
		kind = "Function",
		from = "Client",
		args = { USER_ID },
		rate = { capacity = 8, refillPerSecond = 1 },
	},

	-- One page of comments: { ok, message?, comments: { CommentView }, more: boolean }.
	Board_Comments = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				userId = USER_ID,
				sort = Validate.oneOf({ "new", "top" }),
				page = Validate.number({ min = 1, max = 100, integer = true }),
			}),
		},
		rate = { capacity = 8, refillPerSecond = 1 },
	},

	-- Leave (or replace) your comment on a player's profile; costs the badge's Credits.
	-- The server also allows one text a minute per player. { ok, message? }
	Board_Post = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				userId = USER_ID,
				badge = Validate.oneOf(BadgeIds),
				text = Validate.string({ maxLength = BoardRules.MAX_COMMENT }),
				image = Validate.optional(PICTURE_ID), -- needs the pictures pass
			}),
		},
		rate = { capacity = 3, refillPerSecond = 0.2 },
	},

	-- Remove a comment: your own, or any on your profile. { ok, message? }
	Board_Remove = {
		kind = "Function",
		from = "Client",
		args = { Validate.struct({ userId = USER_ID, by = USER_ID }) },
		rate = { capacity = 5, refillPerSecond = 0.5 },
	},

	-- Thumb up (1), down (-1) or none (0) on a comment. { ok, message? }
	Board_React = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({ userId = USER_ID, by = USER_ID, value = Validate.oneOf({ -1, 0, 1 }) }),
		},
		rate = { capacity = 5, refillPerSecond = 0.5 },
	},

	-- Change your bio ("" clears it). { ok, message? }
	Board_SetBio = {
		kind = "Function",
		from = "Client",
		args = { Validate.string({ maxLength = BoardRules.MAX_BIO }) },
		rate = { capacity = 3, refillPerSecond = 0.2 },
	},

	-- Everyone: this player's board changed (userId).
	Board_Changed = {
		kind = "Event",
		from = "Server",
	},

	-- Someone here just commented on a profile: { userId, target, by, display, badge, text, image? }.
	-- The chat shows it. `text` is "" for viewers who may not read the writer's text.
	Board_Announce = {
		kind = "Event",
		from = "Server",
	},

	-- A comment was removed: (userId of the profile, by). The chat drops its message too.
	Board_Retract = {
		kind = "Event",
		from = "Server",
	},

	-- Whether an asset id is a picture this player could post now. { ok, message? }
	Picture_Check = {
		kind = "Function",
		from = "Client",
		args = { PICTURE_ID },
		rate = { capacity = 6, refillPerSecond = 0.5 },
	},

	-- Decals on Roblox that match some words, a page at a time (needs the pass).
	-- { ok, message?, ids: { number }, more: boolean }
	Picture_Search = {
		kind = "Function",
		from = "Client",
		args = {
			Validate.struct({
				words = Validate.string({ minLength = 2, maxLength = PictureRules.MAX_SEARCH }),
				page = Validate.number({ min = 1, max = PictureRules.MAX_PAGE, integer = true }),
			}),
		},
		rate = { capacity = 8, refillPerSecond = 0.7 },
	},

	-- Post a picture in the room chat: asset id, and the key of what it replies to
	-- (ReplyRules; other clients only look it up). { ok, message?, wait: seconds until the next }
	Picture_Send = {
		kind = "Function",
		from = "Client",
		args = {
			PICTURE_ID,
			Validate.optional(Validate.string({ minLength = 1, maxLength = ReplyRules.MAX_KEY })),
		},
		rate = { capacity = 3, refillPerSecond = 0.2 },
	},

	-- Take a picture out of the chat (its number): your own, or any as host or mod.
	Picture_Remove = {
		kind = "Function",
		from = "Client",
		args = { Validate.number({ min = 1, max = 1e9, integer = true }) },
		rate = { capacity = 5, refillPerSecond = 0.5 },
	},

	-- Put a picture (asset id) on the back of your Gold Deck, 0 = plain gold. Needs both passes.
	-- { ok, message?, wait? }
	Deck_SetPicture = {
		kind = "Function",
		from = "Client",
		args = { Validate.number({ min = 0, max = PictureRules.MAX_ID, integer = true }) },
		rate = { capacity = 3, refillPerSecond = 0.2 },
	},

	-- Take the picture off this player's cards (userId) until the room closes: host and mods.
	Deck_RemovePicture = {
		kind = "Function",
		from = "Client",
		args = { USER_ID },
		rate = { capacity = 5, refillPerSecond = 0.5 },
	},

	-- Every card picture here that you may see: { { userId, image } }.
	Deck_Pictures = {
		kind = "Event",
		from = "Server",
	},

	-- A picture for the chat: { number, by, display, image, reply: key? }.
	Picture_Show = {
		kind = "Event",
		from = "Server",
	},

	-- A picture was taken out of the chat (its number).
	Picture_Gone = {
		kind = "Event",
		from = "Server",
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

	-- Host and mod tools (Room/HostActions says who may do what). Returns { ok = true } or { ok = false, message }.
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

	-- Everyone: a line for the chat when someone is muted, unmuted, kicked or banned
	-- (text, true when it's bad news for them: shown in red).
	Moderation_Announce = {
		kind = "Event",
		from = "Server",
	},

	-- Tells a player something changed for them in the room: mod, host, seat, mute
	-- (text, and the Toast kind that sets its icon and colour).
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
