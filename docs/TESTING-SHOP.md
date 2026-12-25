# Testing saved chips and the one shop

Replaces the chip, price and Keepsake notes in TESTING-M9.md.

## What changed
- Chips are saved and follow you to every room. Everyone starts with 100, once.
- The hourly limits on earning chips are saved too, so changing rooms doesn't restart them.
- One shop with a choice at the top: **Chip shop** or **Credits shop**.
- Seats, nameplates, auras and entrances are bought once and kept for good. There is no separate
  "Keep" price any more. Buy asks you to press Confirm first.
- Emotes are free: everyone has the Emote Wheel. Unused emotes from packs came back as chips. A drink is gone when you finish it or leave.
- Royal Throne: you own it for good, but only one can be on show in a room at a time.
- Credits shop: 4 speaking borders and 4 titles, at 250, 600, 1,500 and 4,000 Credits. Profile frames
  were taken out; anyone who had bought one gets the price back in Credits the next time they join.

## Prices in chips
| Item | Before | Now |
| --- | --- | --- |
| Velvet Chair / VIP Lounge Seat | 300 / 1,500 for one visit | 150 / 400 for good |
| Gold Throne / Royal Throne | 5,000 / 12,000 for one visit | 1,200 / 3,000 for good |
| Nameplates | 300 / 1,000 / 4,000 for one visit | 100 / 300 / 1,000 for good |
| Drinks: Fizz Pop / Slushie / Root Beer Float | 40 / 250 / 600 | 15 / 50 / 100 |
| Rounds: Fizz Pop / Slushie / Root Beer Float | 150 / 500 / 1,200 | 50 / 150 / 300 |
| Emotes | 150 for 5 | free |

An hour in a room pays up to 300 chips. House Prizes are extra, from 100.

## In Studio
You start each test with 50,000 chips and 50,000 Credits so you can try everything. Chips, Credits
and anything you buy in Studio are never saved to your real profile.
- [ ] Shop opens with Chip shop and Credits shop at the top, each with its own tabs.
- [ ] Buy a seat: Buy, then Confirm. It appears on your chair and the button says Worn.
- [ ] Credits shop: buy a border and a title. Your speaking glow and title change.
- [ ] The Emotes button is on the left as soon as you join, without buying anything. G or that button
      opens a round wheel cut into 8 slices. The slice you point at lights up and the middle names it. Pick one: everyone
      sees it and the wheel closes. Clicking the middle or outside the wheel closes it too.
- [ ] The Club panel has a "Spend Credits in the shop" button that opens the Credits shop.

## Robux shop, in Studio
The Robux shop tab only shows in the real game once a pass is on sale (ROBUX-SHOP.md). In Studio it
always shows, with a "Test it (Studio)" button instead of a price. It costs nothing.
- [ ] Before you own a pass: the Shop button and the Robux shop tab say NEW until you open the
      Robux shop (for passes in their first two weeks, `newUntil` in Config/Passes).
- [ ] Each pass is a big card with the pass's picture, what you get and the buy button.
- [ ] VIP: press Test it. Five gold items appear under it with Wear buttons.

## In the published game (publish both places)
- [ ] Note your chips, leave the room, join another: same number.
- [ ] An account that had bought a frame gets a message with the Credits it got back, once.
- [ ] Something you bought is still on in the new room.
