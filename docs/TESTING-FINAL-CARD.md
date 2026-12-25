# Final Card: test steps

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

## Rules
- The same in every table game. Tied players get at most two tiebreakers, each an extra round of the game.
- If some are still tied after the second one, the room goes dark and the dealer lays out cards face down,
  all with different numbers (1 to 12), at least two more than there are tied players.
- Each tied player taps a card. Once someone has it, nobody else can. After 8 seconds the dealer picks for you.
- The cards turn over one by one, and the highest number wins. It can't end in a tie.
- Nobody pays in. The winner gets the same House Prize as always.

## Checklist
1. A tie shows **TIEBREAKER 1 OF 2**, the next one **TIEBREAKER 2 OF 2** ("Tie again and the Final Card decides!").
2. After a third tie: **FINAL CARD!**, the room goes dark and the cards are dealt.
3. Tap a card: your picture lands under it. A card that is taken can't be tapped.
4. The cards nobody took are swept away. The highest card so far glows gold, beaten ones red, and the camera
   goes in for the last one.
5. In the audience, or not tied: tap the name of who you think wins.
6. The prize flies to the winner, and the room is lit as before.
7. With two people: if both tap the same card, only the first gets it. If one leaves before picking, a bot
   picks for them.

A tie is easiest to get in Hands Off with 3 players: never be alone on a pile.

## Tuning
How many tiebreakers, how many cards and all timings are in `src/shared/Games/FinalCard.luau`.
