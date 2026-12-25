# Don't Get the Joker: test steps

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

## Rules
- 3 to 9 players, bots included. 4 rounds with 3 players, 3 with 4 or 5, 2 with 6 or more.
- Everyone gets a few cards (Jacks, Queens, Kings, Aces). One card at the table is the **Joker**.
  Nobody starts with a pair.
- On your turn (10 seconds) you pull a card from the next player who has cards. They can push a card up to
  tempt you, or shuffle.
- A pair is laid down and pays from the mountain of chips: Jacks 100, Queens 200, Kings 300, Aces 400.
  The last round counts double.
- The first to run out of cards are paid for getting out: 300, 200 and 100 with six or more players,
  200 and 100 with four or five, 100 for the first of three. Double in the last round.
- Whoever is left with the Joker loses half their points.
- Once per round, while more than half the cards are left, you can point at who you think has the Joker: 300
  points if they have it right then. Not if you have held it yourself this round.
- Most points wins. A tie is played off by the tied
  players only, at most twice; then the **Final Card** decides (`docs/TESTING-FINAL-CARD.md`).
- The points are only a score. The House Prize (100 Table Chips) is put up by the house; nobody pays
  in. Alone against bots it pays 3 times an hour, shared with the other games.
- Sitting down at a bot's seat takes over its score and cards. **Leave game** and leaving your seat hand yours to a bot.

## Checklist
1. As the host: **Play Game**, then **Don't Get the Joker**. The dealer shuffles, the mountain drops and
   the cards are dealt. The strip says whether you have the Joker.
2. When someone pulls from you: tap one of your cards (or keys 1 to 5) to push it up, and **Shuffle** (E).
   Their hand shows as a red light on the card they reach for.
3. Your turn: the camera goes in on the other player's face and cards. Tap a card to reach for it, and again
   (or **Take it**, E) to pull it.
4. A pair turns over on the table and its chips fly to the player. A card without a pair is shuffled in.
   When someone runs out of cards early, their chips fly in from the dealer: "Ruby is out first: +300".
5. Tap a name on the left to point at who has the Joker. Your row notes "Joker?" there. Nobody else sees it.
6. The last card flies to the middle and turns over. Its owner loses half; then whoever spotted it is paid.
7. In the audience: tap who ends up with the Joker. It keeps count of the ones you called.
8. At the end the House Prize flies to the winner, the dealer claps, and everyone's own chips come back.
9. With two people: neither ever sees the other's cards, and someone who leaves is replaced by a bot with
   their score and cards.

## Tuning
The rules and all timings are in `src/shared/Games/Joker.luau`; the server only runs them. If everyone thinks
for 4 seconds a match takes 4 to 7 minutes.
