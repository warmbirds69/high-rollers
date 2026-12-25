# Hands Off: test steps

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

## Rules
- 3 to 9 players, bots included. Everyone plays all eight rounds; nobody is knocked out.
- There are 3 to 5 piles of chips on the table, more with more players. In each round everyone secretly
  picks one pile (10 seconds; no pick means one is picked for you). All the picks are shown together.
- Alone on a pile: it's yours. Two or more on the same pile: nobody gets it, and it stays.
- A pile nobody took grows for the next round. In the last round every pile counts double.
- Most points after eight rounds wins. A tie is played off by the tied
  players only, at most twice; then the **Final Card** decides (`docs/TESTING-FINAL-CARD.md`).
- The points are only a score. The House Prize (100 Table Chips) is put up by the house; nobody pays
  in. Alone against bots it pays 3 times an hour, shared with the other games.
- Sitting down at a bot's seat takes over its score. **Leave game** and leaving your seat hand yours to a bot.

## Checklist
1. As the host: **Play Game**, then **Hands Off**.
2. The dealer puts chips on the piles, each with its total above it.
3. One button for each pile at the bottom (or the keys 1 to 5). The pile you go for lights up on your
   screen only. The list says who is "ready", never what they picked.
4. When everyone has picked, the camera moves in and each player's card, with their picture, flies to the
   pile they went for. The piles are settled one by one.
5. Alone: the card glows gold and the chips fly to that player. Together: the cards glow red, "HANDS OFF!".
6. In the audience, or not part of a tiebreak: the same buttons call which pile gets taken, or "None". It
   keeps count of the ones you got right.
7. At the end the House Prize flies to the winner, the dealer claps, and everyone's own chips come back.
8. With two people: neither can see the other's pick before the reveal, and someone who leaves is replaced
   by a bot with their score.

## Tuning
The rules and all timings are in `src/shared/Games/HandsOff.luau`; the server only runs them. No simple
habit clearly beats the bots (`tests/unit/HandsOff.spec.luau` checks this).
