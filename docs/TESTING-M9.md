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
