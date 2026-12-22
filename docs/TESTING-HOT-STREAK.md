# Testing Hot Streak (v2 step 1b: chip picking, spin reveal, 5 rounds, cleaner look)

## What changed in 1b
- Matches are 5 rounds (plus a tiebreaker round if first place is tied).
- Chips: click your chip stack once to pick them all (up to 10). Click again to drop them.
  Press on a chip and drag up or down to pick just the chips you sweep.
  Picked chips float off the stack, bob, and get a gold rim; the pill says how many.
- With 2+ chips picked, your cards without a modifier get a purple edge. Click one to
  put the chips on it: the card jumps up, spins fast, flashes, and the modifier name
  pops over it (Holo x1.5 or Gold Foil +10). No more crate strip.
- New card faces (bold rank, one big suit, faint frame; 8s say WILD).
- One slim bar at the top (top card, round, whose turn, what matches, clock line).
  The dock is chips | hand | moves, with the help line floating above the hand.

## Check in Studio
1. Start Hot Streak. The top bar reads "ROUND 1 OF 5".
2. Earn chips (play without drawing). They still drop onto the stack.
3. Click the stack: all chips lift with a gold rim. Click again: they drop back.
4. Press the bottom chip and drag up: only the swept chips lift.
5. With 2+ picked, click a card: spin, flash, modifier. The chip count goes down.
6. Play to round 5: the match ends with the results card.


Room place, Studio. Sync: `cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873`

## Start
1. Press Play, join the table, press the **sparkles** button on the left rail. AI players (🤖)
   fill empty seats up to 4. Seat row -> round avatars on the left (score · chips · 🔥 streak).
2. Banner (top centre): **ROUND 1 / 10** big in gold, whose turn it is, the top card as a small
   card and one line ("Match: ♥ Hearts or a 7 · 8s are wild"), a timer bar.

## The hand (Called Bluff feel)
3. 6 cards deal in from below into a fan. Hover a card: it lifts, grows a little and tilts
   towards your mouse. Click: it rides higher with a gold edge (a soft tick sound). Click again
   to drop it. Drag a card sideways to move it in the fan. "Sort cards" in the panel sorts.
4. Pick several of the same rank: numbers show the order (first must match the suit or the
   rank must match; the last sets the suit). 8s wild: pick a suit.

## Scoring and chips
5. Panel top: SCORE (gold), CHIPS (purple), STREAK (orange) tiles; they pop when they change.
6. Play: cards fly to the middle and slam. Score show, step by step: "You: Pair", base counts
   up (Single 10, Pair 30, Three of a kind 60, Four of a kind 100), each modifier on its own beat
   (✦ GOLD FOIL +10, ✦ HOLO ×1.5 with a camera kick), then "+score", then chips:
   Single 1, Pair 2, Three 4, Four 6, plus streak bonus (+1 at 3-4, +2 at 5-6, +3 at 7+).
7. Draw: one card, turn ends, only your streak resets.

## Rounds
8. Someone empties their hand: after the score show, a **ROUND n / 10 COMPLETE** card shows
   who went out (+100), everyone's change (−5 per card left, red) and the new totals, best first,
   with "Streaks and chips reset. Scores carry on."
9. Next round: new 6-card deal, everyone's streak, fire and chips back to 0, scores kept.
10. After round 10: MATCH OVER card with the winner. A tie for first plays one TIEBREAKER ROUND.

## Still working from before
- Forge a card: drag chips up off the stack, drop on a card (Holo / Gold Foil crate).
- Tag out / tag in, AI players, streak fire and orbiting chips at the chairs.

Next steps: click-to-lift chips and placing them on cards with undo (step 2), Power Cards and
the Forge roll (step 3), the full step-by-step Power Card score event (step 4).
