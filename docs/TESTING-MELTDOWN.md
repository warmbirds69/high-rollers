# Meltdown: test steps

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

## Rules
- 3 to 9 players, bots included. Everyone plays all five rounds; nobody is knocked out.
- The reactor has 12 slices (16 with six or more players). One is melted at the start of a round.
- A spark runs round and stops on a slice. A cool slice melts and the pile grows, by more every time.
  The first spin of a round is always safe.
- Then everyone still in secretly picks **Stay** or **Leave** (10 seconds; no pick means Stay). Whoever
  leaves takes an equal share of the pile, and one more slice melts behind each of them.
- When the spark stops on a melted slice, everyone still in gets nothing from that round.
- Most points after five rounds wins; the last round counts double. A tie is played off by the tied
  players only, at most twice; then the **Final Card** decides (`docs/TESTING-FINAL-CARD.md`).
- The points are only a score. The House Prize (100 Table Chips) is put up by the house; nobody pays
  in. Alone against bots it pays 3 times an hour, shared with the other games.
- Sitting down at a bot's seat takes over its score. **Leave game** and leaving your seat hand yours to a bot.

## Checklist
1. As the host: **Play Game**, then **Meltdown**.
2. The reactor fills the middle of the table. The camera goes in and follows the spark as it slows down.
   On a cool slice: it glows, chips drop on the pile, and the line under the strip counts the melted slices.
   Melted slices sink, burn and carry a dark cross, so they can be told apart in every room by more than
   their colour. The room gets darker and redder as more of them melt.
3. Two buttons at the bottom: **Stay** and **Leave** (or the S and L keys). The list says who is "ready",
   never what they picked.
4. The picks turn over together. A leaver's share flies to their place and the slices behind them melt.
5. A meltdown: fire runs round the reactor from the slice that was hit, then every slice burns, the pile is blown off the table and everyone still in gets +0.
6. Once you're out of the round, or in the audience, tap the name of the player you think leaves next (or
   "Nobody"). It keeps count of the ones you called.
7. At the end the House Prize flies to the winner, the dealer claps, and everyone's own chips come back.
8. With two people: neither can see the other's pick before the reveal, and someone who leaves is replaced
   by a bot with their score.

## Tuning
The rules and all timings are in `src/shared/Games/Meltdown.luau`; the server only runs them. No simple
habit clearly beats the bots (`tests/unit/Meltdown.spec.luau` checks this).
