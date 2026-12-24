local H = require("./Harness")
local B = require("../../src/shared/Social/BoardRules")

local T0 = 1800000000

local function post(board, by, badge, now)
	return B.post(board, { by = by, name = "n", display = "d", text = "hi", badge = badge }, now or T0)
end

return function()
	H.suite("BoardRules", function()
		H.test("each writer counts once, however often they comment", function()
			local board = B.new()
			for i = 1, 5 do
				post(board, 7, "respect", T0 + i * 60)
			end
			H.equal(B.karma(board), 1, "karma")
			H.equal(#board.comments, 1, "comments")
			local ok, previous = post(board, 7, "notcool")
			H.equal(ok, true, "replaced")
			H.equal(previous, 1, "previous")
			H.equal(B.karma(board), -1, "changed to minus")
			post(board, 8, "legend")
			H.equal(B.karma(board), 9, "second writer adds up")
		end)

		H.test("owner removal keeps the karma and stops that writer", function()
			local board = B.new()
			post(board, 7, "notcool")
			H.equal(B.remove(board, 7), true, "removed")
			H.equal(#board.comments, 0, "gone")
			H.equal(B.karma(board), -1, "karma stays")
			H.equal((post(board, 7, "respect")), false, "can't come back")
			H.equal(B.remove(board, 7), false, "nothing left")
		end)

		H.test("withdrawing takes the karma back", function()
			local board = B.new()
			post(board, 7, "legend")
			H.equal(B.withdraw(board, 7), 10, "karma it gave")
			H.equal(B.karma(board), 0, "karma")
			H.equal(B.withdraw(board, 7), nil, "gone")
			H.equal((post(board, 7, "respect")), true, "may comment again")
		end)

		H.test("one text a minute", function()
			local me = B.new()
			H.equal(B.claimText(me, T0), true, "first")
			H.equal(B.claimText(me, T0 + 59), false, "too soon")
			H.equal(B.waitLeft(me.textAt, T0 + 59), 1, "wait")
			H.equal(B.claimText(me, T0 + 60), true, "a minute later")
			H.equal(B.waitLeft(T0 + 9999, T0), 60, "a wrong clock never locks anyone out for long")
		end)

		H.test("writer totals follow changes", function()
			local me = B.new()
			B.tally(me, nil, 10)
			H.equal(`{me.written} {me.given} {me.taken}`, "1 10 0", "gave 10")
			B.tally(me, 10, -1)
			H.equal(`{me.written} {me.given} {me.taken}`, "1 0 1", "changed to minus")
			B.tally(me, -1, nil)
			H.equal(`{me.written} {me.given} {me.taken}`, "0 0 0", "withdrawn")
		end)

		H.test("thumbs: one each, not on your own", function()
			local board = B.new()
			post(board, 7, "respect")
			H.equal(B.react(board, 7, 7, 1), false, "own")
			B.react(board, 7, 9, 1)
			B.react(board, 7, 9, 1)
			B.react(board, 7, 9, -1)
			local view = B.view(board.comments[1], 9)
			H.equal(`{view.up} {view.down} {view.mine}`, "0 1 -1", "switched")
			B.react(board, 7, 9, 0)
			H.equal(B.view(board.comments[1], 9).down, 0, "cleared")
		end)

		H.test("pages, newest or top first", function()
			local board = B.new()
			for i = 1, 20 do
				post(board, i, "respect", T0 + i)
			end
			B.react(board, 3, 99, 1)
			local new, more = B.page(board, "new", 1, 1)
			H.equal(new[1].by, 20, "newest")
			H.equal(#new, 15, "page size")
			H.equal(more, true, "more")
			local rest, after = B.page(board, "new", 2, 1)
			H.equal(#rest, 5, "second page")
			H.equal(after, false, "end")
			H.equal(B.page(board, "top", 1, 1)[1].by, 3, "top")
		end)

		H.test("old comments drop but their karma stays", function()
			local board = B.new()
			for i = 1, B.MAX_COMMENTS + 5 do
				post(board, i, "respect")
			end
			H.equal(#board.comments, B.MAX_COMMENTS, "kept")
			H.equal(B.karma(board), B.MAX_COMMENTS + 5, "karma")
			local _, previous = post(board, 1, "legend")
			H.equal(previous, 1, "a dropped comment still counts as theirs")
		end)

		H.test("clean survives junk and a round trip", function()
			H.equal(B.karma(B.clean(nil)), 0, "nil")
			H.equal(
				B.karma(B.clean({ votes = { a = "x", b = 0 / 0 }, comments = { 1, { by = 2 } } })),
				0,
				"junk"
			)
			local board = B.new()
			post(board, -1, "legend")
			local again = B.clean(board)
			H.equal(B.karma(again), 10, "karma")
			H.equal(again.comments[1].by, -1, "comment")
		end)

		H.test("tidy", function()
			H.equal(B.tidy("  a\n\n b\t c  "), "a b c", "one line")
			H.equal(B.tidy(" \n "), "", "empty")
		end)

		H.test("badges are priced fairly", function()
			for _, badge in B.BADGES do
				H.expect(badge.price >= 50 * math.abs(badge.karma), badge.id)
				H.expect(badge.karma >= -1, "no big minus: " .. badge.id)
			end
		end)
	end)
end
