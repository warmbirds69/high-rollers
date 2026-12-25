# Dealer's Run: test steps

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

## Rules
- 3 to 9 players, bots included. Everyone plays all five runs; nobody is knocked out.
- The deck has two each of the numbers 1 to 12 and is shuffled again for every run. The dealer turns
  two cards to open; those two are always different.
- A card adds its number x 10 x how many cards are out to the pile. The last run counts double.
- Before each new card everyone still in secretly picks **Stay** or **Leave** (10 seconds; no pick means
  Stay). All the picks are turned over together. Whoever leaves splits the pile, so leaving alone takes
  all of it, and those points are safe. Points that don't divide stay on the table.
- A number that is already on the table ends the run. Whoever is still in gets nothing from that run.
- Most points after five runs wins. A tie is played off by the tied
  players only, at most twice; then the **Final Card** decides (`docs/TESTING-FINAL-CARD.md`).
- The points are only a score. The House Prize (100 Table Chips) is put up by the house; nobody pays
  in. Alone against bots it pays 3 times an hour, shared with the other games.
- Sitting down at a bot's seat takes over its score. **Leave game** and leaving your seat hand yours to a bot.

## Checklist
1. As the host: **Play Game**, then **Dealer's Run**.
2. The dealer shuffles, everyone's own chips slide away, and two cards are turned. The pile of black
   chips behind the cards grows, with its total above it.
3. Two buttons at the bottom: **Stay** and **Leave** (or the S and L keys). The line under the strip says
   how many of the cards left end the run. The list says who is "ready", never what they picked.
4. When everyone has picked, the cards in front of the players turn over together. A leaver's share flies
   to their place and stacks up there.
5. The more dangerous the next card is, the longer it is held back, with the camera close on the cards.
6. A repeat: both cards glow red, the chips go back to the house and everyone still in gets +0.
7. Once you're out of the run, or in the audience, tap the name of the player you think leaves next (or
   "Nobody"). It keeps count of the ones you called.
8. At the end the House Prize flies to the winner, the dealer claps, and everyone's own chips come back.
9. With two people: neither can see the other's pick before the reveal, and someone who leaves is
   replaced by a bot with their score.

## Tuning
The rules and all timings are in `src/shared/Games/DealersRun.luau`; the server only runs them. The bots'
three numbers there were found by playing thousands of games: no simple habit beats them at any table size
(`tests/unit/DealersRun.spec.luau` checks this).
