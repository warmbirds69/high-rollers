--!strict
-- Rules for karma, profile comments and bios. Pure (no Roblox services), so it is
-- unit-tested with Lune. BoardService stores one Board per player and applies these.
--
-- Karma: every comment carries a badge worth some karma (below), paid for in Credits.
--  * One comment per writer on each profile. A new one replaces the old one and its
--    karma, so one player can never push someone's karma up or down again and again.
--  * Nobody can comment on their own profile.
--  * Karma does nothing but show on profiles. It can't be spent, traded or bought with Robux.
-- Text rules follow Roblox's chat guidelines for comments: filtered, at most one text a
-- minute per player (comments and bio together), and no replies.

local BoardRules = {}

BoardRules.TEXT_COOLDOWN = 60
BoardRules.MAX_COMMENT = 120 -- characters
BoardRules.MAX_BIO = 160
BoardRules.MAX_COMMENTS = 200 -- kept per profile, oldest dropped first (their karma stays)
BoardRules.MAX_REACTIONS = 200 -- thumbs kept per comment, each way
BoardRules.PAGE_SIZE = 15

export type Badge = { id: string, name: string, karma: number, price: number, art: string }

-- `art` is a name in the client's Icons atlas.
local BADGES: { Badge } = {
	{ id = "respect", name = "Respect", karma = 1, price = 50, art = "heart" },
	{ id = "vibes", name = "Good vibes", karma = 1, price = 50, art = "smile" },
	{ id = "star", name = "Star player", karma = 1, price = 50, art = "star" },
	{ id = "legend", name = "Legend", karma = 10, price = 500, art = "crown" },
	{ id = "notcool", name = "Not cool", karma = -1, price = 50, art = "sick" },
	{ id = "badbeat", name = "Bad beat", karma = -1, price = 50, art = "spade" },
}
BoardRules.BADGES = BADGES

function BoardRules.badge(id: string): Badge?
	for _, badge in BADGES do
		if badge.id == id then
			return badge
		end
	end
	return nil
end

export type Comment = {
	by: number, -- writer's UserId; also the comment's id (one per writer)
	name: string,
	display: string,
	text: string, -- already filtered by Roblox ("" when there is only a picture)
	image: number?, -- asset id of an attached picture (PictureRules)
	badge: string,
	at: number,
	up: { number },
	down: { number },
}

export type Board = {
	-- Received on this profile.
	votes: { [string]: number }, -- writer's UserId -> karma they gave
	blocked: { [string]: boolean }, -- writers whose comment the owner removed
	comments: { Comment }, -- oldest first
	-- About the owner.
	bio: string,
	written: number,
	given: number,
	taken: number, -- stored as a positive number
	textAt: number, -- os.time() of the owner's last comment or bio anywhere
}

function BoardRules.new(): Board
	return {
		votes = {},
		blocked = {},
		comments = {},
		bio = "",
		written = 0,
		given = 0,
		taken = 0,
		textAt = 0,
	}
end

local function count(value: any): number
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return 0
	end
	return math.floor(value)
end

local function text(value: any): string
	return if type(value) == "string" then value else ""
end

local function idList(value: any): { number }
	local result = {}
	if type(value) == "table" then
		for _, id in value do
			if type(id) == "number" and #result < BoardRules.MAX_REACTIONS then
				table.insert(result, id)
			end
		end
	end
	return result
end

-- Returns a safe Board from whatever was stored (nil = nothing yet).
function BoardRules.clean(raw: any): Board
	local board = BoardRules.new()
	if type(raw) ~= "table" then
		return board
	end
	if type(raw.votes) == "table" then
		for id, karma in raw.votes do
			if type(id) == "string" and type(karma) == "number" and karma == karma then
				board.votes[id] = karma
			end
		end
	end
	if type(raw.blocked) == "table" then
		for id, value in raw.blocked do
			if type(id) == "string" and value == true then
				board.blocked[id] = true
			end
		end
	end
	if type(raw.comments) == "table" then
		for _, c in raw.comments do
			if type(c) == "table" and type(c.by) == "number" and BoardRules.badge(text(c.badge)) then
				table.insert(board.comments, {
					by = c.by,
					name = text(c.name),
					display = text(c.display),
					text = text(c.text),
					image = if count(c.image) > 0 then count(c.image) else nil,
					badge = c.badge,
					at = count(c.at),
					up = idList(c.up),
					down = idList(c.down),
				})
			end
		end
	end
	board.bio = text(raw.bio)
	board.written = count(raw.written)
	board.given = count(raw.given)
	board.taken = count(raw.taken)
	board.textAt = count(raw.textAt)
	return board
end

function BoardRules.karma(board: Board): number
	local total = 0
	for _, karma in board.votes do
		total += karma
	end
	return total
end

-- One line, no control characters, single spaces, trimmed.
function BoardRules.tidy(value: string): string
	local line = value:gsub("%c", " "):gsub("%s+", " ")
	return (line:gsub("^ ", ""):gsub(" $", ""))
end

---------------------------------------------------------------- the one-a-minute text limit

-- Seconds until this player may send another comment or bio (0 = now).
function BoardRules.waitLeft(textAt: number, now: number): number
	return math.clamp(textAt + BoardRules.TEXT_COOLDOWN - now, 0, BoardRules.TEXT_COOLDOWN)
end

-- Takes the writer's turn. False (nothing changed) while the last text is too recent.
function BoardRules.claimText(writer: Board, now: number): boolean
	if BoardRules.waitLeft(writer.textAt, now) > 0 then
		return false
	end
	writer.textAt = now
	return true
end

---------------------------------------------------------------- comments

function BoardRules.find(board: Board, by: number): (Comment?, number?)
	for i, comment in board.comments do
		if comment.by == by then
			return comment, i
		end
	end
	return nil, nil
end

export type Post = {
	by: number,
	name: string,
	display: string,
	text: string,
	image: number?,
	badge: string,
}

-- Puts a comment on the board. Returns false if the owner removed one from this writer
-- before. Also returns the karma this writer had given here until now (nil = none).
function BoardRules.post(board: Board, post: Post, now: number): (boolean, number?)
	local badge = BoardRules.badge(post.badge)
	local key = tostring(post.by)
	if not badge or board.blocked[key] then
		return false, nil
	end
	local previous = board.votes[key]
	local _, index = BoardRules.find(board, post.by)
	if index then
		table.remove(board.comments, index)
	end
	board.votes[key] = badge.karma
	table.insert(board.comments, {
		by = post.by,
		name = post.name,
		display = post.display,
		text = post.text,
		image = post.image,
		badge = badge.id,
		at = now,
		up = {},
		down = {},
	})
	while #board.comments > BoardRules.MAX_COMMENTS do
		table.remove(board.comments, 1)
	end
	return true, previous
end

-- The writer takes their own comment back, with its karma. Returns the karma it gave.
function BoardRules.withdraw(board: Board, by: number): number?
	local comment, index = BoardRules.find(board, by)
	if not comment or not index then
		return nil
	end
	local key = tostring(by)
	local karma = board.votes[key]
	table.remove(board.comments, index)
	board.votes[key] = nil
	return karma or 0
end

-- The profile's owner removes a comment. The words go and that writer can't comment
-- here again, but the karma stays: otherwise everyone would wipe their minus votes.
function BoardRules.remove(board: Board, by: number): boolean
	local _, index = BoardRules.find(board, by)
	if not index then
		return false
	end
	table.remove(board.comments, index)
	board.blocked[tostring(by)] = true
	return true
end

-- Updates a writer's own totals: karma they gave one profile went from `before` to
-- `after` (nil = no comment).
function BoardRules.tally(writer: Board, before: number?, after: number?)
	local function add(karma: number?, sign: number)
		if karma then
			writer.written = math.max(0, writer.written + sign)
			if karma > 0 then
				writer.given = math.max(0, writer.given + karma * sign)
			else
				writer.taken = math.max(0, writer.taken - karma * sign)
			end
		end
	end
	add(before, -1)
	add(after, 1)
end

-- A thumb up (1), down (-1) or none (0) on someone's comment. Doesn't change karma.
-- False if the comment is gone or is the voter's own.
function BoardRules.react(board: Board, by: number, voter: number, value: number): boolean
	local comment = BoardRules.find(board, by)
	if not comment or by == voter then
		return false
	end
	for _, list in { comment.up, comment.down } do
		local at = table.find(list, voter)
		if at then
			table.remove(list, at)
		end
	end
	local list = if value > 0 then comment.up else comment.down
	if value ~= 0 and #list < BoardRules.MAX_REACTIONS then
		table.insert(list, voter)
	end
	return true
end

---------------------------------------------------------------- what other players see

export type CommentView = {
	by: number,
	name: string,
	display: string,
	text: string,
	hidden: boolean?, -- the viewer may not read this player's text
	image: number?,
	imageHidden: boolean?, -- there is a picture the viewer may not see
	badge: string,
	at: number,
	up: number,
	down: number,
	mine: number, -- the viewer's own thumb: 1, -1 or 0
}

export type Summary = {
	karma: number,
	comments: number,
	bio: string,
	written: number,
	given: number,
	taken: number,
}

function BoardRules.summary(board: Board): Summary
	return {
		karma = BoardRules.karma(board),
		comments = #board.comments,
		bio = board.bio,
		written = board.written,
		given = board.given,
		taken = board.taken,
	}
end

function BoardRules.view(comment: Comment, viewer: number): CommentView
	return {
		by = comment.by,
		name = comment.name,
		display = comment.display,
		text = comment.text,
		image = comment.image,
		badge = comment.badge,
		at = comment.at,
		up = #comment.up,
		down = #comment.down,
		mine = if table.find(comment.up, viewer) then 1 elseif table.find(comment.down, viewer) then -1 else 0,
	}
end

export type Sort = "new" | "top"

-- One page of comments (page 1 = first), and whether more follow.
function BoardRules.page(board: Board, sort: Sort, page: number, viewer: number): ({ CommentView }, boolean)
	local order = {}
	for i, comment in board.comments do
		table.insert(order, { comment = comment, index = i, score = #comment.up - #comment.down })
	end
	table.sort(order, function(a, b)
		if sort == "top" and a.score ~= b.score then
			return a.score > b.score
		end
		return a.index > b.index
	end)
	local views = {}
	local first = (page - 1) * BoardRules.PAGE_SIZE + 1
	for i = first, math.min(#order, first + BoardRules.PAGE_SIZE - 1) do
		table.insert(views, BoardRules.view(order[i].comment, viewer))
	end
	return views, #order > first + BoardRules.PAGE_SIZE - 1
end

-- "+3", "−2", "0"
function BoardRules.signed(n: number): string
	return if n > 0 then `+{n}` elseif n < 0 then `−{-n}` else "0"
end

return table.freeze(BoardRules)
