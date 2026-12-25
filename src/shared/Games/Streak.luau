--!strict
-- The House Prize, and how it grows while a table keeps playing. Pure rules, the same for
-- every table game.
--
-- After a match the people at the table vote on playing the same game again. Each match in a
-- row makes the House Prize bigger, up to a limit; when the vote fails, or another game is
-- picked, it starts over. Now and then a match is a Golden Game with a much bigger prize.
-- That one doesn't count for the size: the next match has the prize this one would have had.
--
-- The prize is always put up by the house: nobody pays in, and nobody can buy or do anything
-- to make a Golden Game more likely.

local Streak = {}

Streak.START = 100 -- House Prize in Table Chips
Streak.STEP = 100 -- more for every match in a row
Streak.MOST = 500
Streak.GOLDEN = 1000
Streak.GOLDEN_CHANCE = 1 / 15 -- of any match but the room's first, and never two in a row

Streak.VOTE_FROM = 4.5 -- seconds after a match is won: the winner gets their moment first
Streak.VOTE_TIME = 12
Streak.RESULT_TIME = 1.4 -- how long the result of the vote is seen

-- The Golden Game's opening, in seconds from its start.
Streak.POUR_FROM = 1.7 -- chips start falling
Streak.POUR_TIME = 2
Streak.SLAM = 4 -- the pile is complete
Streak.CLEAR = 6.4 -- the chips go to the dealer
Streak.GOLDEN_TIME = 7.2

export type State = {
	game: string, -- its id in Config/Games
	games: number, -- won in a row, Golden ones too
	steps: number, -- how many times the prize has gone up
	golden: boolean, -- whether the next match, or the one being played, is a Golden Game
}

function Streak.new(): State
	return { game = "", games = 0, steps = 0, golden = false }
end

-- What the House Prize is without a Golden Game.
function Streak.usual(s: State): number
	return math.min(Streak.START + s.steps * Streak.STEP, Streak.MOST)
end

function Streak.prize(s: State): number
	return if s.golden then Streak.GOLDEN else Streak.usual(s)
end

-- The streak is over. A Golden Game that wasn't played to the end stays the next one, so
-- starting and leaving matches is no way to look for one.
function Streak.stop(s: State)
	s.game, s.games, s.steps = "", 0, 0
end

-- A match of `game` starts.
function Streak.begin(s: State, game: string)
	if s.game ~= game then
		Streak.stop(s)
		s.game = game
	end
end

-- A match has been won. `roll`: a random number from 0 to 1.
function Streak.won(s: State, roll: number)
	s.games += 1
	s.steps += if s.golden then 0 else 1
	s.golden = not s.golden and roll < Streak.GOLDEN_CHANCE
end

-- Whether they play again: at least half of the votes. Who doesn't vote doesn't count.
function Streak.passes(yes: number, no: number): boolean
	return yes > 0 and yes >= no
end

return table.freeze(Streak)
