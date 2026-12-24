--!strict
-- Club economy rules (M10): Credits, the Daily Vault streak, the House Allowance,
-- levels, career ranks and Prestige. Pure functions so the server and tests share them.
--
-- Credits (CR) are saved in the profile and only ever come from the fixed rewards
-- below: no randomness, never bought with Robux, never traded. Prestige (PR) comes
-- only from level milestones and can't be bought or exchanged. Credits buy borders,
-- frames and titles in the Credits shop (Config/Cosmetics); nothing stakes them on an
-- outcome.

local EconomyRules = {}

local DAY = 86400
EconomyRules.DAY = DAY

EconomyRules.STUDIO_CREDITS = 50000 -- Studio tests only (RunService:IsStudio), never saved

---------------------------------------------------------------- Daily Vault
-- One claim per UTC day. Claiming on consecutive days builds a streak; the reward
-- climbs over a 7-day week, then the week repeats at the top value it reached.
-- Missing a whole day starts the streak again at day 1. Fixed amounts, no chance.
EconomyRules.VAULT_REWARDS = { 100, 125, 150, 175, 200, 250, 400 }
EconomyRules.VAULT_XP = 25

export type Vault = { streak: number, lastDay: number } -- lastDay = UTC day number, 0 = never

function EconomyRules.dayOf(now: number): number
	return math.floor(now / DAY)
end

-- The streak day (1-7) the next claim pays for.
function EconomyRules.nextVaultDay(vault: Vault, now: number): number
	local today = EconomyRules.dayOf(now)
	if vault.lastDay > 0 and today - vault.lastDay <= 1 then
		if today == vault.lastDay then
			return ((vault.streak - 1) % 7) + 1
		end
		return (vault.streak % 7) + 1
	end
	return 1
end

function EconomyRules.canClaimVault(vault: Vault, now: number): boolean
	return EconomyRules.dayOf(now) > vault.lastDay
end

-- Seconds until the next UTC day starts (when the vault opens again).
function EconomyRules.secondsToReset(now: number): number
	return (EconomyRules.dayOf(now) + 1) * DAY - now
end

-- Claims today's vault. Returns the Credits paid and the new vault, or nil if
-- today's vault was already claimed.
function EconomyRules.claimVault(vault: Vault, now: number): (number?, Vault)
	if not EconomyRules.canClaimVault(vault, now) then
		return nil, vault
	end
	local today = EconomyRules.dayOf(now)
	local streak = if vault.lastDay > 0 and today - vault.lastDay == 1 then vault.streak + 1 else 1
	local reward = EconomyRules.VAULT_REWARDS[((streak - 1) % 7) + 1]
	return reward, { streak = streak, lastDay = today }
end

---------------------------------------------------------------- daily first room visit
EconomyRules.ROOM_VISIT_REWARD = 50
EconomyRules.ROOM_VISIT_XP = 10

-- True when the first room visit of this UTC day hasn't been paid yet.
function EconomyRules.roomVisitDue(lastPaidDay: number, now: number): boolean
	return EconomyRules.dayOf(now) > lastPaidDay
end

---------------------------------------------------------------- House Allowance
-- A player below ALLOWANCE_BELOW Credits is topped back up to ALLOWANCE_TO, at most
-- once every 24 hours (saved in the session-locked profile, so it holds across servers).
EconomyRules.ALLOWANCE_BELOW = 100
EconomyRules.ALLOWANCE_TO = 300

-- Credits to add now (0 if not due).
function EconomyRules.allowance(credits: number, lastAllowanceAt: number, now: number): number
	if credits >= EconomyRules.ALLOWANCE_BELOW then
		return 0
	end
	if lastAllowanceAt > 0 and now - lastAllowanceAt < DAY then
		return 0
	end
	return EconomyRules.ALLOWANCE_TO - credits
end

---------------------------------------------------------------- table games
-- Fixed rewards for finishing a table game, the same however you played; a win adds
-- a fixed bonus. Solo games (only AI opponents) pay Credits a few times a day.
EconomyRules.GAME_FINISH = 50
EconomyRules.GAME_WIN = 30
EconomyRules.GAME_FINISH_XP = 40
EconomyRules.GAME_WIN_XP = 20
EconomyRules.SOLO_PAID_PER_DAY = 3

-- Credits for one finished game. soloPaidToday = solo games already paid today.
function EconomyRules.gameCredits(won: boolean, solo: boolean, soloPaidToday: number): number
	if solo and soloPaidToday >= EconomyRules.SOLO_PAID_PER_DAY then
		return 0
	end
	return EconomyRules.GAME_FINISH + (if won then EconomyRules.GAME_WIN else 0)
end

---------------------------------------------------------------- levels and ranks
-- XP for time spent in rooms (per active 2-minute tick), the vault and room visits.
EconomyRules.TICK_XP = 10
EconomyRules.TICK_XP_SEATED = 15
EconomyRules.MAX_LEVEL = 200

-- XP needed to go from `level` to `level + 1`.
function EconomyRules.xpToNext(level: number): number
	return 100 + 25 * (level - 1)
end

-- Level (1+), XP into that level, and XP needed for the next one.
function EconomyRules.levelOf(xp: number): (number, number, number)
	local level = 1
	local left = math.max(0, xp)
	while level < EconomyRules.MAX_LEVEL and left >= EconomyRules.xpToNext(level) do
		left -= EconomyRules.xpToNext(level)
		level += 1
	end
	return level, left, EconomyRules.xpToNext(level)
end

export type Rank = { name: string, from: number, color: string }

local RANKS: { Rank } = {
	{ name = "Newcomer", from = 1, color = "#A9A4B6" },
	{ name = "Regular", from = 6, color = "#7FC8A9" },
	{ name = "Established", from = 16, color = "#6FA8FF" },
	{ name = "Distinguished", from = 31, color = "#B38CFF" },
	{ name = "Elite", from = 51, color = "#FF8FB1" },
	{ name = "High Roller", from = 76, color = "#D4AF37" },
	{ name = "Legend", from = 101, color = "#FFE08A" },
}
EconomyRules.RANKS = RANKS

function EconomyRules.rankOf(level: number): Rank
	local result = EconomyRules.RANKS[1]
	for _, rank in EconomyRules.RANKS do
		if level >= rank.from then
			result = rank
		end
	end
	return result
end

-- Prestige for reaching a level milestone.
EconomyRules.PRESTIGE_AT = { [25] = 1, [50] = 2, [75] = 3, [100] = 5 }

-- Prestige earned by levelling from `from` to `to` (milestones passed on the way).
function EconomyRules.prestigeBetween(from: number, to: number): number
	local total = 0
	for level, amount in EconomyRules.PRESTIGE_AT do
		if level > from and level <= to then
			total += amount
		end
	end
	return total
end

-- "1,234"
function EconomyRules.format(n: number): string
	local text = tostring(math.floor(n))
	local out = text:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

return EconomyRules
