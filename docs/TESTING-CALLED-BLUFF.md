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
- The host or a mod starts it with the gold **Play Game** button. Only players at the table play. While you're in a match you can't leave
  your seat (Leave table, Change seat and Leave are hidden).
- **Leave game** (press twice, bottom left): a bot plays your spot on with your chips and cards, and
  you stay in your seat. No robot sits in your chair while you're in it. It works when you're
  knocked out too.
- **Join game**: anyone at the table who isn't playing (and wasn't knocked out) can take over a bot's
  spot mid-match (Join game under the claim banner). You move into that seat.
- The match keeps going while at least one human is in it; it stops when none are left.
- Rewards are fixed: +50 Credits for finishing, +30 for a win, plus XP, if you made at least 2
  moves in your spot. Leaving before you are out gives nothing.
  Solo games pay Credits 3 times a day.
- Not in the game, on purpose: betting chips, raising stakes, all-in, or a pot players pay into. That is simulated gambling under Roblox rules. The House Prize is put up by the house only.

## Checklist
1. Press **Play Game** at the bottom centre and pick Called Bluff. The seat row is replaced by the players
   (a list on the left like Dealer's Run: name, cards held, chips; your own row is purple, a gold edge
   = their turn, a green name = they are talking), and one centred dock at the bottom: [Sort/Shuffle] [your hand] [move panel],
   plus the **claim banner** (top centre). The Raise / Call buttons no longer flicker.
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
6. Try Leave table during a match: it's hidden, and seat moves are refused. Press Leave game twice: you stay in your seat. Alone, the game ends right away; with other people in it, it goes on and Join game puts you back in.
7. Win: WINNER! + confetti, then Credits in a toast.

## 50 red chips, House Prize and the dealer (2026-12-24)

- Everyone starts with **50 red match chips** (5 red chips on the felt, 10 each, with a red count tag).
  A lost call moves 10 to the player who won the call. They are not your own chips.
- Your own Table Chips towers are now **all gold**, and stay inside the card area, apart from the red stack.
- The **House Prize** pill sits at the top of the banner: 100 in round 1, +100 each round, max 500.
  About 1 round in 20 is a purple **Lucky round** worth 1,000, then it goes back to the normal amount.
- A glowing gold pile slides from the dealer's tray to the middle as each round starts.
  When the match ends, it slides to the last player standing, who gets the prize as Table Chips
  (your chip pill goes up). Solo games pay it at most 3 times an hour.
- **Dealer:** an R15 character in the pinstripe suit, swoop hair and Neoclassic body stands behind the tray.
  Every 4 to 9 seconds he does a small move: look around, look at a seated player, tap fingers,
  adjust a sleeve, cross arms, lean on the table, shift weight, scratch his head, look at the cards, or sigh.

### Check in Studio
1. Press Play. The dealer stands behind the chip tray (the Output says "dealer is at the table").
   If his clothes are missing, the Output shows "couldn't look up asset ..."; send me that line.
2. Watch him for 30 seconds: he should move now and then, smoothly, never snapping.
3. Start Called Bluff: the board shows "50 chips" in red, the banner shows "HOUSE PRIZE · 100 CHIPS",
   and the gold pile slides to the middle.
4. Lose a call: 10 red chips move to the winner of the call. After the next deal the prize says 200.
5. Win the match: the pile slides to you, a toast says "+N chips", and your chip pill goes up.
6. Multiplayer: Test tab, Clients and Servers, 2 players, Start. Both windows should show the dealer
   doing the same move at the same time.

## Update 2 (2026-12-24): prize per game, new chips and cards, dealer shuffle and deal

- The House Prize now grows **per finished game**: 100, 200, 300, 400, 500 (max). About 1 game in 20 is a
  purple **Lucky game** worth 1,000, then it goes back to the normal amount. A game stopped early doesn't count.
- The winner gets the prize **plus the match chips they won** (all the players' 50s), added to their own chips.
- Your own chips: purple-to-blue crown chips with gold inserts; the colour drifts and the crown on top shines.
- Match chips: black with gold inserts and a gold ring. No count tags: **hover or click** a stack to see it.
- Cards: black and gold. The light slides across them as you move the mouse over your hand or move the camera.
- When a game starts, the camera drops low in front of the dealer while he shuffles (3 riffles), then follows
  the first card he throws and goes back to normal. Each round he deals one card at a time round the table.
  Your hand stays empty and each card pops in as his card lands in front of you.

### Check in Studio
1. Start a game: the camera shows the shuffle, follows the first card, then returns.
2. Your hand fills in one card at a time, in time with the 3D cards landing at your seat.
3. After each call, the next round is dealt again (no camera this time).
4. Win: the toast says "+N chips (House Prize ... + ... match chips)". The next game's prize is 100 higher.
5. Hover a black chip stack: it outlines and shows whose chips and how many.

## Update 3 (2026-12-24): the dealer runs the game, AI players are real characters

- The dealer has his own warm spotlight and a violet rim light, and his face and hands now have skin colour
  (before, his head showed up black).
- Game start: the House Prize pile sits in front of him, he puts both hands on it, leans in and pushes it to
  the middle of the table; it glides, bumps and settles. The camera stays low beside the pile. Then he shuffles.
- During the game he turns his head and body to watch whoever's turn it is.
- When a call is revealed he points at the player who lost it. When someone wins, he applauds them.
- AI players are real R15 characters in the Mr. Robot bundle, sitting in their seats. The floating robot
  icons over the table are gone.

### Check in Studio
1. Start a solo game: 3 robots appear sitting in the AI seats, facing the table, in the same sitting pose as players.
   If one stands, the Output says "didn't sit" or "sit animation failed"; send me that line.
2. The dealer pushes the gold pile in with his hands; it follows his hands, then slides on and settles.
3. Watch him look at each player as the turn moves round. After a reveal he points at the loser.
4. Win or lose the game: he claps towards the winner.
5. Known: the room camera still sits behind him. The map thread is moving it (or him) so you see his face.

## Update 4 (2026-12-24): short games, full tables

- A game is **5 rounds** (one call each). A lost call costs a set amount by round: **10, 10, 20, 20, 30**
  chips (never more than the loser has; nobody picks it). The banner shows "ROUND 2/5 · … · LOSER −10".
- Last one standing still wins early. Otherwise after round 5 the **most chips wins**. Tied leaders share
  the House Prize equally (and each keeps their match chips).
- The first claim of a round starts at a quarter of the cards on the table (9 players, 45 cards: at least 11).
- 6 or more players play with two decks (80 cards), so a full table of 9 gets 5 cards each.
- Turns are 10 seconds (AI players take 1 to 2.5 s). The dealer deals faster (0.16 s a card).
- Hard stop at 9 minutes: the chips decide. No new round starts in the last minute.
- Simulated length (`lune run tests/sim_bluff.luau`, 400 AI games each): 3 players 1.5 min with AI speed,
  4.8 min if every human used all 10 s; 4 players 1.6 / 5.0; 6 players 1.8 / 6.0; 9 players 2.2 / 7.3
  (worst game 9.1, where the hard stop kicks in).

### Check in Studio
1. Solo game: the banner shows ROUND 1/5 and LOSER −10. Round 3 says −20, round 5 says −30.
2. Lose a call in round 3: your stack drops by 20 and the reveal says "You lose 20 chips".
3. The game ends after round 5 even if nobody is out; whoever has the most chips gets the pile.
4. Your turn timer runs 10 seconds.

## Update 5 (2026-12-24): a bit longer, clearer stakes

Replaces the round numbers in update 4.
- Rounds by table size: 3-4 players 8 rounds, 5-6 players 7, 7-9 players 6. A lost call costs 10 chips in the
  first third of the game, 20 in the middle third, 30 at the end.
- AI players think 2 to 3.5 s and don't call so early, so you get to call.
- Simulated (`lune run tests/sim_bluff.luau`, you + AI at a normal pace): about 3.6 to 3.8 minutes at every
  table size. You get a turn where you can call about 11 times (3 players) to 4 times (9 players) per game,
  and in no game did you never get one. The 9-minute hard stop still caps a slow table.
- New line under the top strip, always in plain words:
  - your turn with a claim: "Vega says the whole table has at least 4 Kings (Jokers count). Call Bluff if you
    don't believe it: fewer, and Vega loses 20 chips; that many or more, and you lose 20 chips. Or raise."
  - your turn to open: what to claim, the minimum, and what losing costs.
  - otherwise: round x of y (or LAST ROUND), what a lost call costs, who leads, what the winner gets.
- The move panel says what you can lose under the buttons.

### Check in Studio
1. Solo game: the line under the strip explains each turn; the round count shows 1/8.
2. You get several turns to Call Bluff before the game ends; it ends after round 8 (or when one is left).
3. Round 4 says a lost call costs 20, round 7 says 30.
