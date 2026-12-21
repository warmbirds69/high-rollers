# Called Bluff: test steps (solo with AI)

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

## How it plays
- Real cards: Jacks, Queens, Kings and Aces in all four suits, plus purple Jokers, which are
  wild. 40 cards in all, and everyone starts with 5 purple life chips (real chips).
- On your turn you make a claim about ALL hands together ("at least 4 Kings"), or you call
  the last claim a bluff.
  - A raise must be more cards, or the same number of a higher rank (J < Q < K < A).
- After a call, everyone's cards flip face up on the table, and the loser's top chip
  slides across the felt onto the winner's stack. If the claim was true, the caller
  loses a chip and the other one of the two TAKES it onto their stack (ayds). If not, the claimer loses it to the caller. Each new round you get as many cards as you
  have lives. The last player with lives wins.
- AI players take the empty table seats. They have no avatar, only a 🤖 badge over their seat.
- Rewards are fixed: +50 Credits for finishing, +30 more and bonus XP for a win. Solo games
  pay Credits 3 times a day, and XP after that.

## Checklist
1. Sit at the table (Join table). A new **star button** is on the left rail.
2. Click it. 3 AI seats light up with 🤖 badges, everyone gets face-down cards and 5 purple
   life chips, and a slim bar appears above the seat row: the claim on the left, your hand as
   real cards in the middle.
3. On your turn, the right side shows – count +, J Q K A, **Raise to …** and **Call Bluff**.
   Raise only lights up for a legal claim. Call Bluff only works once there is a claim.
4. The AI players think for 1–3 s, then raise. A gold bubble over their cards shows their claim.
   The player whose turn it is has a gold outline on their cards.
5. Call a bluff: all cards flip face up for about 5 s, the loser's chip slides to the dealer's tray, and a toast says whether it was true.
6. Let your 25 s timer run out once: a careful move is made for you.
7. Play to the end. A winner banner shows, then "You won!" / "finished" with Credits in a toast,
   and the Club pill goes up.
8. Pressing the star while a match is running says one is already running.

## Not tested yet
- Multiplayer (2+ people at the table), and leaving mid-match (your seat turns into an AI).
- A player who sits down mid-match just watches until the next match.

## Never added
- Putting chips into the middle as bets (a pot). That is simulated gambling under Roblox rules, even with free chips.

## Scoreboard (TV style)
- Bottom left: one row per player with headshot (🤖 for AI), cards (only yours face up), name, chip count and a tag (YOUR TURN / THINKING / CLAIMED 5 K / OUT), and the claim to beat under them.
- The move bar above the seat row only shows on your turn.
