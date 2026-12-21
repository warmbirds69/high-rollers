# Called Bluff: test steps

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

## Rules
- Real cards: Jacks, Queens, Kings and Aces in all four suits, plus Jokers (wild). Everyone starts
  with 5 chips and holds one card per chip (max 5).
- On your turn: claim "at least N <rank>" about ALL hands together (a raise is more cards, or
  the same number of a higher rank: J < Q < K < A), or **Call Bluff** on the last claim.
- After a call, the cards flip. If the claim was true the caller loses a chip, otherwise the
  claimer does, and the other one of the two takes it. You're out at 0. The last player in wins.
- Only players at the table can start or play. While you're in a match you can't leave
  your seat (Leave table, Change seat and Leave are hidden). **Forfeit** (click twice) gets you out.
- The match stops as soon as no human is left in it (it never keeps running between AI players).
- Rewards are fixed: +50 Credits for finishing, +30 for a win, plus XP. Forfeit gives nothing.
  Solo games pay Credits 3 times a day.
- Not in the game, on purpose: betting chips, raising stakes, all-in, a pot. That is simulated gambling under Roblox rules.

## Checklist
1. Sit at the table and press the **star** on the left rail. The seat row is replaced by the scoreboard
   (bottom left), your **hand** (big cards, bottom centre), the **move panel** (right of the hand)
   and the **claim banner** (top centre).
2. Hand: hover a card (it lifts), drag it left/right (the others make room), **Sort** and **Shuffle**.
   Cards rest still (no idle sway) and deal in from below each round.
3. Your turn: "YOUR TURN" pops, the hand hops, and the gold timer bar runs under the banner.
   Pick a count and a rank card, then **Raise to …**, or **Call Bluff!**.
4. Reveal: TRUE! or BLUFF! slams in with a shake, the count ticks up ("3 Kings on the table · claimed 4"),
   the matching cards on the felt light up gold one by one. Then the chip steal: the camera
   punches in on the loser's stack, the chip rips up and flies (camera chasing), SLAMS onto the
   taker's stack with a shockwave and camera shake, everything on the table jumps, and the
   taker's chips float back into their stack one by one, glowing purple. Camera returns after.
5. Win 2+ calls in a row: "🔥 ON FIRE ×n" over your hand, with flickering flames under it.
6. Try Leave table during a match: it's hidden, and seat moves are refused. Forfeit, then it comes back.
7. Win: WINNER! + confetti, then Credits in a toast.
