# Testing Hot Streak (step 1: core game, streaks, chips)

Room place, Studio. Sync: `cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873`

1. Press Play. Join the table if you're in the audience.
2. Press the **sparkles** button on the left rail ("Play Hot Streak"). AI players (🤖) fill
   empty seats up to 4. The seat row is replaced by the round avatars on the left (score,
   chips and 🔥 streak under each name), and the bottom shows your hand with Play / Draw.
3. The banner (top centre): round, whose turn it is, the top card drawn as a small card with
   one plain line ("Match: ♥ Hearts or a 7 · 8s are wild", or "Nothing matches. Draw a card"),
   and a timer bar. Under Play there's a one-line hint for what to do next.
4. Click cards to pick them. Cards you can't play are dimmed on your turn. Pick several of the
   same rank: the numbers show the order they go down. The FIRST must match the suit (or the
   rank must match); the LAST sets the next suit. 8s are wild: pick a suit for them.
5. Press **Play**. The cards fly from your spot to the middle and slam (camera kick, dust). The
   score show counts the base, shows × multiplier and slams the score in, with chips and streak.
6. Your **chip stack** (bottom left, beside the hand) gets one green chip per chip earned,
   dropping in hard with a click and a jolt.
7. Keep playing without drawing: the 🔥 number over your chair goes up, fire grows behind it,
   chips orbit you from streak 3 (6 at 5, 10 at 8), sparks from 5, blue-hot flame at 8.
   AI players' streaks show the same way.
8. Press **Draw**: you draw one card, your turn ends, and only YOUR streak drops to 0.
9. Empty your hand: "went out", +150 base. After a short break the next round deals. After 3
   rounds the highest score wins and the fixed Credits/XP reward toast appears.
10. Tag out (click twice): an AI keeps your spot. Join table + sparkles button: tag back in.
11. Try the star (Called Bluff) while Hot Streak runs: it says Hot Streak is being played.

## Forging a card (chips -> modifier)

12. Earn at least 2 chips. The tag above your stack says "Drag chips up, drop on a card".
13. Press on the stack and drag UP: chips lift off one by one (a tick each), the tag shows how
    many and the odds ("5 chips · Holo 40% · Foil 60%"). 10 chips max = 80% Holo.
14. Keep holding and move onto a card in your hand (it gets a blue outline), let go.
15. The Forge opens: a strip of Holo / Gold Foil tiles scrolls under the gold marker, slows
    and stops on your result. The card flashes and now shows a rainbow sheen + "HOLO ×1.5"
    (or a gold border + "FOIL +10"). Your chips drop by what you spent.
16. Play that card: the score show adds "✦ HOLO ×1.5" and the multiplier is 1.5x bigger.
17. AI players forge sometimes too (a short line appears: "Nova put 6 chips on a card: Holo!").
18. Let go away from your cards (or with 1 chip): the chips drop back, nothing is spent.

Modifiers stay on a card until it's played; a new round deals new cards (modifiers go).
Power Cards (the lineup with Crown, Reaper...) are still to come.
Chips are match-only: they reset to 0 every match and never touch Credits.
