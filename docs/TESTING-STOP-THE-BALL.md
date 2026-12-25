# Stop the Ball and the game picker: test steps

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

## Rules
- Everyone at the table has a ball racing round the rim. You get one tap: your ball drops into a
  lane and slides about a quarter of the way round before it stops.
- The balls furthest from the gold target go out: 9 > 7 > 5 > 3 > 2 > 1, about 80 seconds a game.
- Round 1 shows a white line: brake as you cross it. Later rounds are Full speed, Reverse, Lights
  out and Moving target; the white line shows for a moment before each of them. A person who was just knocked out picks the next one.
- Balls in the same lane bump each other. Nothing is random once a round starts.
- The House Prize (100 Table Chips) is put up by the house. Nobody pays in. Alone against AI
  players it pays 3 times an hour, shared with Called Bluff.
- Sit down at an AI player's seat and you take over its ball. Leave the table and an AI player
  takes over yours.
- **Leave game** (press twice, under the list of players): you stay in your seat and a bot plays your
  ball on. The game goes on while a real person is in it and ends when only bots are left. You're
  back in from the next game.

## Checklist
1. As the host, a gold **Play Game** button sits at the bottom centre when no game is running.
   Other players don't see it. Press it: two pictures, one line each, a Play button each.
   Each game has a **Bots** switch and a number. Bots only get free seats: with 3 people at a table of 9
   the most is 6, and the number follows people sitting down or leaving. Too few players (Called Bluff
   needs 3, Stop the Ball 2) greys out Play and says so. Whoever leaves mid-game is still replaced by a
   bot, so the game can go on.
2. Pick **Stop the Ball**. The dealer ducks, heaves the wheel over his head and slams it onto the
   table with both hands: the screen shakes, a gold ring races out and everyone's chips jump and
   rattle. Then the chips slide away so nothing is in front of the wheel, and the room bar at the top
   hides until the game is over.
3. Your ball has a thick white outline and a YOU tag, and your row in the list is purple with a
   white outline. 3, 2, 1, GO. Press **STOP** or Space. The strip at the top tells you how far off you are, and the
   list on the left fills in, closest first.
4. The knocked-out balls fly off the wheel. If you're knocked out you pick the next round.
5. At the end the prize chips fly to the winner, the dealer claps, the wheel goes away and the
   chips, the room bar and the Play Game button come back.
6. Click a player as the host: **Make mod**. They get the Play Game button too (only that; the other
   host tools stay yours). It lasts until the server closes. **Remove mod** takes it back.
7. Regular players never see the button. When the host leaves, someone else becomes host (TESTING-MODS-AND-HANDS.md).

## Using it in a new map
Nothing to set up for a normal table: the game finds the middle and the free space from the
map's `Markers/CardArea_1`, `CardArea_2`, ... parts and scales the wheel to fit.
For an unusual table add a part called `GameSpot` to `Markers`: its top is where the wheel stands and
its shorter side is how wide the wheel is. The wheel itself is one model,
`src/shared/Models/BallWheel.rbxm` (made by `tools/models/ball-wheel`).
