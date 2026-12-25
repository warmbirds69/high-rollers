--!strict
-- Karma, profile comments and bios (rules: Shared/Social/BoardRules).
--
-- Stored in their own DataStore, one key per player, NOT in the session-locked profile:
-- a comment has to reach its owner's key from whatever server the writer is in. Every
-- change goes through UpdateAsync, so writes from several servers never lose each other.
--
-- Text (Roblox chat guidelines for comments): filtered for everyone before it is stored,
-- one submission a minute per player across servers, no replies, and only between players
-- whose Roblox settings let them read each other. The unfiltered text is never kept.
-- A comment can carry a picture, with or without words (PictureService); it takes the same
-- turn. Players whom Roblox doesn't allow shared content (IsContentSharingAllowed) can't write
-- comments or a bio, and see only the badge of other players' comments.
--
-- Studio tests read the real boards but never save: their Credits are test Credits.
--
-- Each player's karma is shown through the Player attribute HR_Karma.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextService = game:GetService("TextService")

local BoardRules = require(ReplicatedStorage.Shared.Social.BoardRules)
local NetServer = require(ReplicatedStorage.Shared.Net.Server)
local Log = require(ReplicatedStorage.Shared.Util.Log)
local ChatAccess = require(script.Parent.ChatAccess)
local EconomyService = require(script.Parent.EconomyService)
local PictureService = require(script.Parent.PictureService)
local ProfileService = require(script.Parent.ProfileService)

type Board = BoardRules.Board
type Result = { ok: boolean, message: string? }

local STORE_NAME = "HR_Boards_v1"
local FRESH_SECONDS = 30 -- how long this server trusts its copy of a board
local UNAVAILABLE = "Profiles can't be reached right now. Try again in a moment."

local mayRead = ChatAccess.mayRead

-- Comments and bios are shared content as well as text, so writing and reading them needs
-- both chat and Roblox's content sharing policy (IsContentSharingAllowed).
local function mayChat(player: Player): boolean
	return PictureService.maySee(player) and ChatAccess.mayChat(player)
end

local BoardService = {}

local isStudio = RunService:IsStudio()
local cache: { [number]: { board: Board, at: number } } = {}
local busy: { [Player]: boolean } = {}

local store: DataStore? = nil
do
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(STORE_NAME)
	end)
	if ok then
		store = result
	else
		Log.warn("Board", `DataStore unavailable: {result}`)
	end
end

local function fail(message: string): Result
	return { ok = false, message = message }
end

---------------------------------------------------------------- storage

-- Keeps a copy while the player is here, and shows their karma.
local function remember(userId: number, board: Board)
	local player = Players:GetPlayerByUserId(userId)
	if player then
		cache[userId] = { board = board, at = os.clock() }
		player:SetAttribute("HR_Karma", BoardRules.karma(board))
	end
end

local function read(userId: number): Board?
	local entry = cache[userId]
	if entry and (isStudio or os.clock() - entry.at < FRESH_SECONDS) then
		return entry.board
	end
	local current = store
	local ok, result = pcall(function()
		local data = assert(current, "no DataStore") :: DataStore
		return data:GetAsync(`u_{userId}`)
	end)
	local board: Board
	if ok then
		board = BoardRules.clean(result)
	elseif isStudio then
		board = BoardRules.new() -- a test without API access
	elseif entry then
		return entry.board -- an outage: the last copy is better than nothing
	else
		Log.warn("Board", `read {userId} failed: {result}`)
		return nil
	end
	remember(userId, board)
	return board
end

type Outcome = "saved" | "refused" | "error"

-- Applies `change` to a player's board and saves it. `change` may run more than once
-- (UpdateAsync retries), must not yield, and returns false to leave the board as it is.
local function update(userId: number, change: (Board) -> boolean): Outcome
	local saved: Board? = nil
	local function apply(board: Board): Board?
		saved = if change(board) then board else nil
		return saved
	end
	if isStudio then
		apply(BoardRules.clean(read(userId)))
	else
		local current = store
		local ok, err = pcall(function()
			local data = assert(current, "no DataStore") :: DataStore
			data:UpdateAsync(`u_{userId}`, function(raw: any): (any, any)
				return apply(BoardRules.clean(raw)), { userId }
			end)
		end)
		if not ok then
			Log.warn("Board", `save {userId} failed: {err}`)
			return "error"
		end
	end
	local board = saved
	if not board then
		return "refused"
	end
	remember(userId, board)
	return "saved"
end

---------------------------------------------------------------- who may read or write text

local function hideUnreadable(viewer: Player, views: { BoardRules.CommentView })
	if #views == 0 then
		return
	end
	local chats = mayChat(viewer)
	for _, view in views do
		if not mayRead(viewer, chats, view.by) then
			view.text = ""
			view.hidden = true
			view.image = nil
		end
	end
end

-- The text as everyone may see it, or nil and why not.
local function filter(player: Player, text: string): (string?, string?)
	local ok, result = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
			:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(result) ~= "string" then
		Log.warn("Board", `filter failed: {result}`)
		return nil, "Roblox couldn't check that text. Try again in a moment."
	elseif result ~= text then
		return nil, "Roblox's filter blocked part of that. Try different words in a minute."
	end
	return result, nil
end

-- Runs one request of a player at a time.
local function exclusive(player: Player, run: () -> Result): Result
	if busy[player] then
		return fail("One moment, still working on the last one.")
	end
	busy[player] = true
	local ok, result = pcall(run)
	busy[player] = nil
	if not ok then
		Log.warn("Board", `request failed: {result}`)
		return fail(UNAVAILABLE)
	end
	return result
end

-- Checks and filters text from a player ("" = only a picture), taking their turn for this minute.
local function submitText(player: Player, text: string): (string?, string?)
	if not mayChat(player) then
		return nil, "Your Roblox settings don't let you write to other players."
	end
	local now = os.time()
	local left = 0
	local outcome = update(player.UserId, function(mine)
		left = BoardRules.waitLeft(mine.textAt, now)
		return BoardRules.claimText(mine, now)
	end)
	if outcome == "error" then
		return nil, UNAVAILABLE
	elseif outcome == "refused" then
		return nil, `You can write again in {left} seconds.`
	end
	if text == "" then
		return "", nil
	end
	return filter(player, text)
end

---------------------------------------------------------------- requests

local function get(player: Player, userId: number): any
	if not Players:GetPlayerByUserId(userId) then
		return fail("That player has left.")
	end
	local board = read(userId)
	if not board then
		return fail(UNAVAILABLE)
	end
	local summary = BoardRules.summary(board)
	if summary.bio ~= "" and not mayRead(player, mayChat(player), userId) then
		summary.bio = ""
	end
	local latest = BoardRules.page(board, "new", 1, player.UserId)[1]
	local mine = BoardRules.find(board, player.UserId)
	hideUnreadable(player, { latest })
	local writer = read(player.UserId)
	return {
		ok = true,
		board = summary,
		latest = latest,
		mine = mine and BoardRules.view(mine, player.UserId),
		blocked = board.blocked[tostring(player.UserId)] == true,
		wait = if writer then BoardRules.waitLeft(writer.textAt, os.time()) else 0,
	}
end

local function comments(player: Player, request: { userId: number, sort: BoardRules.Sort, page: number }): any
	if not Players:GetPlayerByUserId(request.userId) then
		return fail("That player has left.")
	end
	local board = read(request.userId)
	if not board then
		return fail(UNAVAILABLE)
	end
	local views, more = BoardRules.page(board, request.sort, request.page, player.UserId)
	hideUnreadable(player, views)
	return { ok = true, comments = views, more = more }
end

-- Shows a new comment in everyone's chat, each viewer getting only text they may read.
local function announce(writer: Player, target: Player, badge: string, text: string, image: number?)
	for _, viewer in Players:GetPlayers() do
		task.spawn(function()
			local readable = mayRead(viewer, viewer == writer or mayChat(viewer), writer.UserId)
			if viewer.Parent then
				NetServer.fire("Board_Announce", viewer, {
					userId = target.UserId,
					target = target.DisplayName,
					by = writer.UserId,
					display = writer.DisplayName,
					badge = badge,
					text = if readable then text else "",
					image = if readable then image else nil,
				})
			end
		end)
	end
end

type PostRequest = { userId: number, badge: string, text: string, image: number? }
local function post(player: Player, request: PostRequest): Result
	local target = Players:GetPlayerByUserId(request.userId)
	local badge = BoardRules.badge(request.badge)
	local text = BoardRules.tidy(request.text)
	local image = request.image
	if not target or not badge then
		return fail("That player has left.")
	elseif target == player then
		return fail("You can't comment on your own profile.")
	elseif text == "" and not image then
		return fail("Write something first.")
	end
	-- Before the minute's turn is taken, so a wrong ID costs nothing.
	local imageProblem = image and (PictureService.problem(player) or PictureService.check(image))
	if imageProblem then
		return fail(imageProblem)
	end
	-- Credits only count while the profile is being saved.
	if ProfileService.status(player) ~= "Saved" and not isStudio then
		return fail("Your profile isn't being saved right now, so Credits can't be spent.")
	end
	local short = `That costs {badge.price} Credits, and you don't have enough.`
	local profile = ProfileService.get(player)
	if not profile or profile.economy.credits < badge.price then
		return fail(short)
	end
	local board = read(target.UserId)
	if board and board.blocked[tostring(player.UserId)] then
		return fail("This player isn't taking comments from you.")
	elseif not mayRead(target, mayChat(target), player.UserId) then
		return fail("Roblox's settings don't let this player get text from you.")
	end

	local filtered, problem = submitText(player, text)
	if not filtered then
		return fail(problem or UNAVAILABLE)
	end
	if not EconomyService.spendCredits(player, badge.price) then
		return fail(short)
	end
	local previous: number? = nil
	local now = os.time()
	local outcome = update(target.UserId, function(theirs)
		local ok, before = BoardRules.post(theirs, {
			by = player.UserId,
			name = player.Name,
			display = player.DisplayName,
			text = filtered,
			image = image,
			badge = badge.id,
		}, now)
		previous = before
		return ok
	end)
	if outcome ~= "saved" then
		EconomyService.refundCredits(player, badge.price)
		return fail(
			if outcome == "refused" then "This player isn't taking comments from you." else UNAVAILABLE
		)
	end
	update(player.UserId, function(mine)
		BoardRules.tally(mine, previous, badge.karma)
		return true
	end)
	NetServer.fireAll("Board_Changed", target.UserId)
	announce(player, target, badge.id, filtered, image)
	if target.Parent then
		NetServer.fire("Economy_Notice", target, `{player.DisplayName} left a comment on your profile.`)
	end
	Log.info("Board", `{player.Name} commented on {target.Name} ({BoardRules.signed(badge.karma)} karma)`)
	return { ok = true }
end

local function remove(player: Player, request: { userId: number, by: number }): Result
	if request.by == player.UserId then
		local karma: number? = nil
		local outcome = update(request.userId, function(board)
			karma = BoardRules.withdraw(board, player.UserId)
			return karma ~= nil
		end)
		if outcome == "error" then
			return fail(UNAVAILABLE)
		elseif outcome == "saved" then
			update(player.UserId, function(mine)
				BoardRules.tally(mine, karma, nil)
				return true
			end)
		end
	elseif request.userId == player.UserId then
		local outcome = update(request.userId, function(board)
			return BoardRules.remove(board, request.by)
		end)
		if outcome == "error" then
			return fail(UNAVAILABLE)
		end
	else
		return fail("You can only remove your own comments, or ones on your profile.")
	end
	NetServer.fireAll("Board_Changed", request.userId)
	NetServer.fireAll("Board_Retract", request.userId, request.by)
	return { ok = true }
end

local function react(player: Player, request: { userId: number, by: number, value: number }): Result
	if not Players:GetPlayerByUserId(request.userId) then
		return fail("That player has left.")
	end
	local outcome = update(request.userId, function(board)
		return BoardRules.react(board, request.by, player.UserId, request.value)
	end)
	if outcome == "error" then
		return fail(UNAVAILABLE)
	elseif outcome == "refused" then
		return fail("That comment is gone.")
	end
	return { ok = true }
end

local function setBio(player: Player, raw: string): Result
	local text = BoardRules.tidy(raw)
	local filtered: string? = ""
	if text ~= "" then
		local problem
		filtered, problem = submitText(player, text)
		if not filtered then
			return fail(problem or UNAVAILABLE)
		end
	end
	local outcome = update(player.UserId, function(mine)
		mine.bio = filtered or ""
		return true
	end)
	if outcome ~= "saved" then
		return fail(UNAVAILABLE)
	end
	NetServer.fireAll("Board_Changed", player.UserId)
	return { ok = true }
end

---------------------------------------------------------------- lifecycle

function BoardService.init()
	NetServer.handle("Board_Get", get)
	NetServer.handle("Board_Comments", comments)
	local function handle(name: string, run: (Player, any) -> Result)
		NetServer.handle(name, function(player: Player, request: any): Result
			return exclusive(player, function()
				return run(player, request)
			end)
		end)
	end
	handle("Board_Post", post)
	handle("Board_Remove", remove)
	handle("Board_React", react)
	handle("Board_SetBio", setBio)
end

function BoardService.start()
	Players.PlayerAdded:Connect(function(player)
		read(player.UserId)
	end)
	Players.PlayerRemoving:Connect(function(player)
		cache[player.UserId] = nil
		busy[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(read, player.UserId)
	end
end

return BoardService
