--!strict
-- The saved player profile: its shape, defaults and upgrades.
-- Pure (no Roblox services), so it is unit-tested with Lune.
--
-- Rules:
--  * Every load goes through migrate(): missing or broken fields get safe defaults,
--    older versions are upgraded step by step, nothing unknown is kept.
--  * A profile written by NEWER code (higher version) is never overwritten by older
--    code: migrate() refuses it and the server runs that player without saving.
--  * Bump VERSION and add a step to UPGRADES whenever the shape changes.

local ProfileSchema = {}

ProfileSchema.VERSION = 1

-- A new visit is counted when the player was away at least this long, so
-- teleporting between the Lounge and a room doesn't count as a new visit.
ProfileSchema.VISIT_GAP_SECONDS = 30 * 60

-- followSpeakers: the room camera cuts to whoever talks (false = fixed room view).
-- roomSound: the room's quiet music and background sounds.
-- potatoMode: plainer graphics on this player's screen, for slow devices.
export type Settings = {
	uiScale: number,
	reducedMotion: boolean,
	followSpeakers: boolean,
	roomSound: boolean,
	potatoMode: boolean,
}

-- Equipped cosmetics (Config/Cosmetics ids; "" = the default item). Kept as plain
-- strings here so this module stays pure; Cosmetics.resolve checks the ids on use.
-- Added without a version bump: older code simply drops the field.
export type Equipped = { border: string, frame: string, title: string }

-- Chip-shop Keepsakes (Config/SessionShop ids) bought with Table Chips and kept across
-- servers. owned: item ids; worn: category -> item id ("" or missing = none).
export type Keepsakes = { owned: { string }, worn: { [string]: string } }

export type Economy = {
	credits: number,
	prestige: number,
	xp: number,
	vault: { streak: number, lastDay: number },
	roomBonusDay: number, -- UTC day the first-room-visit bonus was last paid
	allowanceAt: number, -- os.time() of the last House Allowance
	soloDay: number, -- UTC day of soloPaid
	soloPaid: number, -- solo table games paid Credits that day
}

export type Profile = {
	version: number,
	createdAt: number, -- os.time() of the first join
	lastSeenAt: number, -- os.time() of the last load or save
	visits: number, -- separate visits (see VISIT_GAP_SECONDS)
	playSeconds: number, -- total time in HIGH ROLLERS
	roomsCreated: number,
	roomsVisited: number,
	chipsEarned: number, -- Table Chips earned in all rooms, ever (never spent down)
	economy: Economy,
	settings: Settings,
	cosmetics: Equipped,
	keepsakes: Keepsakes,
}

local UI_SCALES = { 0.9, 1, 1.1, 1.25 }

function ProfileSchema.defaultSettings(): Settings
	return { uiScale = 1, reducedMotion = false, followSpeakers = true, roomSound = true, potatoMode = false }
end

function ProfileSchema.newEconomy(): Economy
	return {
		credits = 0,
		prestige = 0,
		xp = 0,
		vault = { streak = 0, lastDay = 0 },
		roomBonusDay = 0,
		allowanceAt = 0,
		soloDay = 0,
		soloPaid = 0,
	}
end

function ProfileSchema.new(now: number): Profile
	return {
		version = ProfileSchema.VERSION,
		createdAt = now,
		lastSeenAt = now,
		visits = 0,
		playSeconds = 0,
		roomsCreated = 0,
		roomsVisited = 0,
		chipsEarned = 0,
		economy = ProfileSchema.newEconomy(),
		settings = ProfileSchema.defaultSettings(),
		cosmetics = { border = "", frame = "", title = "" },
		keepsakes = { owned = {}, worn = {} },
	}
end

local function count(value: any): number
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return math.floor(value)
end

local function time(value: any, fallback: number): number
	if type(value) ~= "number" or value ~= value or value <= 0 or value == math.huge then
		return fallback
	end
	return math.floor(value)
end

function ProfileSchema.isUiScale(value: any): boolean
	return table.find(UI_SCALES, value) ~= nil
end

local function settings(value: any): Settings
	local result = ProfileSchema.defaultSettings()
	if type(value) == "table" then
		if ProfileSchema.isUiScale(value.uiScale) then
			result.uiScale = value.uiScale
		end
		if type(value.reducedMotion) == "boolean" then
			result.reducedMotion = value.reducedMotion
		end
		if type(value.followSpeakers) == "boolean" then
			result.followSpeakers = value.followSpeakers
		end
		if type(value.roomSound) == "boolean" then
			result.roomSound = value.roomSound
		end
		if type(value.potatoMode) == "boolean" then
			result.potatoMode = value.potatoMode
		end
	end
	return result
end

local function equipped(value: any): Equipped
	local result = { border = "", frame = "", title = "" }
	if type(value) == "table" then
		for _, key in { "border", "frame", "title" } do
			local id = value[key]
			if type(id) == "string" and #id <= 40 then
				(result :: any)[key] = id
			end
		end
	end
	return result
end

local function economy(value: any): Economy
	local result = ProfileSchema.newEconomy()
	if type(value) == "table" then
		result.credits = count(value.credits)
		result.prestige = count(value.prestige)
		result.xp = count(value.xp)
		result.roomBonusDay = count(value.roomBonusDay)
		result.allowanceAt = count(value.allowanceAt)
		result.soloDay = count(value.soloDay)
		result.soloPaid = count(value.soloPaid)
		if type(value.vault) == "table" then
			result.vault = { streak = count(value.vault.streak), lastDay = count(value.vault.lastDay) }
		end
	end
	return result
end

local MAX_KEEPSAKES = 200

local function keepsakes(value: any): Keepsakes
	local result: Keepsakes = { owned = {}, worn = {} }
	if type(value) ~= "table" then
		return result
	end
	local seen: { [string]: boolean } = {}
	if type(value.owned) == "table" then
		for _, id in value.owned do
			if type(id) == "string" and #id <= 40 and not seen[id] and #result.owned < MAX_KEEPSAKES then
				seen[id] = true
				table.insert(result.owned, id)
			end
		end
	end
	if type(value.worn) == "table" then
		local count = 0
		for category, id in value.worn do
			if type(category) == "string" and #category <= 20 and type(id) == "string" and seen[id] then
				count += 1
				if count > 10 then
					break
				end
				result.worn[category] = id
			end
		end
	end
	return result
end

-- Upgrade steps: UPGRADES[n] turns a version-n table into version n+1 (in place).
local UPGRADES: { [number]: (data: { [string]: any }) -> () } = {}

-- Returns a clean, current Profile from whatever was stored (nil = new player).
-- Returns nil and "newer" when the data comes from a newer version of the game.
function ProfileSchema.migrate(raw: any, now: number): (Profile?, string?)
	if raw == nil then
		return ProfileSchema.new(now), nil
	end
	if type(raw) ~= "table" then
		return ProfileSchema.new(now), "reset"
	end
	local version = if type(raw.version) == "number" then math.floor(raw.version) else 1
	if version > ProfileSchema.VERSION then
		return nil, "newer"
	end
	local data = table.clone(raw)
	while version < ProfileSchema.VERSION do
		local step = UPGRADES[version]
		if step then
			step(data)
		end
		version += 1
	end
	local createdAt = time(data.createdAt, now)
	return {
		version = ProfileSchema.VERSION,
		createdAt = createdAt,
		lastSeenAt = time(data.lastSeenAt, createdAt),
		visits = count(data.visits),
		playSeconds = count(data.playSeconds),
		roomsCreated = count(data.roomsCreated),
		roomsVisited = count(data.roomsVisited),
		chipsEarned = count(data.chipsEarned),
		economy = economy(data.economy),
		settings = settings(data.settings),
		cosmetics = equipped(data.cosmetics),
		keepsakes = keepsakes(data.keepsakes),
	},
		nil
end

-- Called once per server join, after loading.
function ProfileSchema.onJoin(profile: Profile, now: number)
	if profile.visits == 0 or now - profile.lastSeenAt >= ProfileSchema.VISIT_GAP_SECONDS then
		profile.visits += 1
	end
	profile.lastSeenAt = now
end

-- What other players may see on a profile card.
export type Summary = {
	memberSince: number,
	playSeconds: number,
	visits: number,
	roomsCreated: number,
	roomsVisited: number,
	chipsEarned: number,
	xp: number,
	prestige: number,
}

function ProfileSchema.summary(profile: Profile): Summary
	return {
		memberSince = profile.createdAt,
		playSeconds = profile.playSeconds,
		visits = profile.visits,
		roomsCreated = profile.roomsCreated,
		roomsVisited = profile.roomsVisited,
		chipsEarned = profile.chipsEarned,
		xp = profile.economy.xp,
		prestige = profile.economy.prestige,
	}
end

-- "1,234,567"
function ProfileSchema.formatCount(n: number): string
	local text = tostring(math.floor(n))
	local out = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

-- "3h 20m", "45m", "under a minute"
function ProfileSchema.formatPlaytime(seconds: number): string
	local minutes = math.floor(seconds / 60)
	if minutes < 1 then
		return "under a minute"
	end
	local hours = math.floor(minutes / 60)
	minutes %= 60
	if hours == 0 then
		return `{minutes}m`
	elseif minutes == 0 or hours >= 100 then
		return `{hours}h`
	end
	return `{hours}h {minutes}m`
end

return table.freeze(ProfileSchema)
