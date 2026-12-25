> Chips, prices and Keepsakes have changed since: see TESTING-SHOP.md.

# Testing Milestone 9a: Table Chips

What's new: chips you earn while you're in a room, chip towers at your seat, and a Chip shop
with nameplates, auras and reactions. Chips disappear when you leave the room. Anything you
**Keep** (a Keepsake) is saved to your profile and follows you to every server.

## Sync (Room place)
1. Open Command Prompt and run:
   ```
   taskkill /IM rojo.exe /F
   cd %USERPROFILE%\Documents\high-rollers
   git pull
   rojo serve room.project.json
   ```
2. Creator Hub > HIGH ROLLERS > Places > Room > Edit in Studio.
3. Plugins > Rojo > Connect.
4. Home > Game Settings > Security: "Enable Studio Access to API Services" must be ON
   (Keepsakes save to your profile).
5. Press Play.

Do the same for the Lounge later (`rojo serve lounge.project.json`) so Keepsakes show there too.

## Studio test tip: give yourself chips
Earning is slow on purpose. To test pricier items, while playing click **Home > Test > Current: Client**
so it switches to **Server**, then paste this into the Command Bar and press Enter:
```
require(game.ServerScriptService.Room.ChipService).give(game.Players:GetPlayers()[1], 2000, "studio test")
```
Switch back to **Client** to keep playing. This only works in Studio's server view; players can't run it.

## Checklist (Studio, solo)
- [ ] The room header shows a gold chip pill with **100** when you join.
- [ ] A small chip tower appears at your seat (on the table in front of a table seat, or next to an audience chair).
- [ ] Wait 2 minutes: chips go up by 10 (+5 at the table, +5 if you chatted in the last 2 minutes). New chips drop onto the tower.
- [ ] Clicking the chip pill (or the sparkles button on the left rail) opens the Chip shop.
- [ ] Nameplates tab: Buy "Gold Nameplate" (200). Your chips go down, a gold nameplate appears above your head, and chat shows "<you> bought the Gold Nameplate".
- [ ] Auras tab: Buy an aura (needs 500, use the tip above). Particles appear around your avatar.
- [ ] Reactions tab: Play Confetti (50). Confetti bursts at your avatar. Pressing again within 5 seconds is refused.
- [ ] Buying with too few chips shows "Not enough chips" and spends nothing.
- [ ] Wear / take off an owned item switches it on your avatar.
- [ ] Keep (Keepsake): Confirm, chips go down by the bigger price, the row shows "Kept".
- [ ] Once you own an item (bought or kept), it has no Buy or Keep button anymore, only Wear / Worn.
- [ ] Audience mics: Leave table. A note says audience mics are off and your mic badge shows muted. Join table: you can talk again.
- [ ] Stop and press Play again: chips are back to 100 and session items are gone, but your Keepsake is still worn.

## Needs a second player (live game)
- [ ] Audience players can't be heard by anyone (try with a second voice account in the audience).
- [ ] Other players see your nameplate, aura, reactions and chip tower.
- [ ] Host bonus: the host gets +20 every 5 minutes while 2+ people are in the room.
- [ ] Very tall towers (280+ chips) wobble, and a full tower tips over and starts a new one next to it.

## Rules kept
Chips are never bet, staked or used to join anything. They can't be bought with Robux,
sent to other players or turned into Credits. Every item is a fixed price with no random rewards.

---

# Testing Milestone 9b: seats, drinks, entrances

New tabs in the Chip shop: **Seats**, **Drinks**, **Entrances**. The chat column is also
open as soon as you join (the chat button still hides it).

Sync the Room (PowerShell, one line), then Rojo > Connect and Play:
```
cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873
```
Use the Studio tip above to give yourself 5,000 chips first.

## Checklist (Studio, solo)
- [ ] Chat is open the moment you join.
- [ ] Seats: buy **Velvet Chair** (250). Your chair turns purple velvet with gold studs. Leave table / Join table: the new chair follows you to your new seat, and the old seat looks normal again.
- [ ] Wear the **VIP Lounge Seat** (700) and **Gold Throne** (1,500) in turn; each replaces the last.
- [ ] **Royal Throne** (3,000): towering throne with a crown and a spotlight. It has no Keep button (one per room).
- [ ] Drinks: buy **Classic Coupe** (100). A glass appears in your right hand and the row shows a countdown ("9:59 left").
- [ ] Buy **Crystal Flute**: it replaces the coupe (one drink at a time). Sparkles rise from it.
- [ ] **Toast** (50) with a drink: your arm raises the glass, a clink plays and sparkles burst. Without a drink it says you need one first.
- [ ] Entrances: buy **Spotlight Entrance** (600). It plays right away; then Leave table and Join table: a spotlight, gold burst and chime play when you sit.
- [ ] **Red Carpet Entrance** (1,200): a red carpet with gold edges rolls out behind your table seat, then a camera flash.
- [ ] Keep a seat or entrance, stop, press Play again: it's still on.

## Needs a second player (live game)
- [ ] Only one Royal Throne: while one player owns it, the other sees "Taken by <name>". When the owner leaves, it's free again.
- [ ] Everyone sees each other's chairs, glasses, toasts and entrances.
- [ ] A drink disappears after 10 minutes and can be bought again.

If the clink/chime makes no sound or prints a sound warning in Output, tell me and I'll swap the sound.

## Chip stacks (update)
- [ ] Your stack is real chips: gold 1,000, purple 500, black 100, green 25, red 5, white 1, biggest first. Each chip has a lighter face and six edge spots.
- [ ] Studio starts you at 50,000: about two and a half towers of gold chips.
- [ ] Buy something: chips lift off the stack, and a 1,000 chip breaks into change, so the stack always adds up to your balance.
- [ ] Towers taller than 14 chips sway gently.

## Drinks and reaction plays (update)
- [ ] Buy a drink: your right arm bends to hold a bigger glass in front of you, and every 10 seconds or so you take a sip (arm to mouth and back).
- [ ] Reactions and the Toast are packs: "Buy 5 · 200" (Toast 5 for 150). After buying, a button with a count badge appears on the left rail. Each click plays one for the room and the count goes down; at 0 the button goes away.
- [ ] The Toast button with a drink: you raise your glass high with a clink. Without a drink it says you need one first.
- [ ] Plays you haven't used reset when you leave the room.

## Simpler shop and new drinks (update, replaces the drink and price notes above)
- [ ] The shop has 4 tabs: **Seats**, **Drinks**, **Flair** (nameplates, auras, entrances under small headings) and **Emotes**.
- [ ] Prices: Velvet Chair 300, VIP Lounge Seat 1,500, Gold Throne 5,000, Royal Throne 12,000; nameplates 300 / 1,000 / 4,000; auras 1,500 / 6,000; entrances 2,500 / 8,000; emote packs 150.
- [ ] Emotes now include **Throw Up**: a 🤮 face floats up and a green splash comes out in front of you.
- [ ] Drinks: **Draft Soda Pitcher** (250) is a big glass pitcher with brown soda and a foamy head; **Sparkling Grape Juice** (600) is a huge dark bottle with glowing purple fizzing juice and a gold top. Both are big, held out in front of you facing the room.
- [ ] With a drink, click or tap any empty part of the screen (not a button, not a player): the arm brings the drink to the mouth, the head tips back, drops fly out, then a 😋 (or a 💨 after soda) pops up. The drink level goes down over the 10 minutes.
- [ ] Toast still raises the drink high with a clink.

## Chugging (update, replaces the drink notes above)
- [ ] Drinks are now a number of chugs: Draft Soda Pitcher 8, Sparkling Grape Juice 16 (the pricier one has more). The shop row shows "n slurps left".
- [ ] Holding a drink: your arm holds it up in front of your chest.
- [ ] Click any empty spot: you chug it. The drink goes up to your mouth, your head tips back and bobs three times with splashes, then 😋 (or 💨 after soda).
- [ ] The level in the glass drops after each chug. On the last chug the drink disappears and chat says you finished it. You can buy another.
- [ ] Toast: the drink goes up high with a clink.
- [ ] These animations are built in code on each screen. They need an R15 avatar (R6 just holds the drink). Please also check them once in the live game.

## Sloshing liquid and the free toast (update)
- [ ] Toast is no longer in the shop. While holding a drink, press **Q**: you raise it high with a clink. (Not while typing in chat.)
- [ ] When you chug, the liquid runs towards the mouth of the pitcher/bottle as it tips up, and its top stays level.
- [ ] The level goes down smoothly while you swallow, a bit each chug, until it's empty.

## Chip pile hover (update)
- [ ] Move the mouse over anyone's chip pile: the whole pile gets a gold outline and a tag shows "Your chips" or "<name>'s chips" with the exact total.
- [ ] Moving off the pile hides it; the number updates if their chips change while you hover.

## Drinks and treating the table

Nothing here may look like alcohol (Roblox allows that only in 18+ games): cans, slushies
and a root beer float with its ice cream. No bar glasses, bottles, plain mugs with a head or swaying,
and no drinks standing about as decoration in the rooms.

1. Open the Chip shop, **Drinks** tab. There are three: Fizz Pop (a little can of orange soda),
   Giant Slushie and Root Beer Float, cheapest first, each with a picture of the real model.
2. Buy one. It sits in your right hand. Click an empty part of the screen to drink, press Q to
   raise it. The slushie and the float stay nearly upright and you sip through the straw; the can tips
   up. The slushie turns into a clear cup from the top down and the ice cream sinks with the soda.
3. Sit at the table and press **Treat table** on any drink. One lands in front of everyone at the
   table (AI players too), everybody thumps it down at the same moment, drinks it and puts it down.
4. If you were holding your own drink, it comes back afterwards with the same slurps left.
5. When you finish a drink you burp, with one small nod. Your character never sways and the screen
   never waves. Emotes can't be played while you are drinking ("Finish your drink first.").
6. It needs someone at the table, and there is a 12 second pause in between.
