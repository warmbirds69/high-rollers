# Play again, streaks and Golden Games: how to test

## What it does
- About 5 seconds after a game is won, everyone at the table votes: **Play again** or **I'm out** (12 seconds, or until everyone has voted). The audience sees the vote without buttons.
- At least half of the votes keeps it going. Whoever doesn't vote doesn't count, but is dealt in. Whoever votes no sits the next game out and keeps their seat.
- The House Prize starts at 100 for every game and goes up by 100 for each game in a row, up to 500. It goes back to 100 when the vote fails, everyone leaves, or another game is picked.
- Now and then a game is a **Golden Game**: chips pour onto the table and the House Prize is 1000 for that game. The next game has the prize this one would have had. It is about 1 in 15, never the room's first game and never two in a row. Leaving and starting again doesn't roll again.
- If a map change is waiting, there is no vote; the streak goes on if the same game is picked again.
- The house puts up the whole prize; nobody pays in. Playing alone still pays at most three House Prizes an hour.

## Checklist
1. Finish a game: the vote comes up with "Next House Prize: 200 chips". Vote yes: the next game starts by itself and the strip says "Game 2 in a row!".
2. Let the clock run out, or vote no: "THE STREAK ENDS", and the table is free.
3. Two people, one yes and one no: the game goes on and the one who said no watches from their seat.

To see a Golden Game quickly, set `Streak.GOLDEN_CHANCE` to 1 **in Studio only**: every second game is one.

## Tuning
Prizes, the chance and all timings are in `src/shared/Games/Streak.luau`.
