# M10 Club economy: test steps

What's new: saved **Credits**, **XP / levels / career ranks**, **Prestige**, the **Daily Vault**
(a 7-day streak of fixed Credits), the **first room of the day** bonus and the
**House Allowance**. All of it is saved in your profile (DataStore), in both places.

Sync the Room in PowerShell, then Rojo > Connect in Studio and press Play:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

(Lounge: same with `lounge.project.json --port 34872`.) Studio needs
"Enable Studio Access to API Services" on (it already is).

## Checklist
1. Top right, left of Settings, there's a new **Club pill**: `Lv 1  ◆ 350`. A gold dot means
   today's vault is unopened.
   - A brand-new profile has 0 Credits, so the House Allowance tops it up to **300** first.
     A toast says so after the loading screen. In a room, "First room of the day: +50
     Credits" follows, so you should see 350.
2. Click the pill to open **The Club**: rank name in its colour, Level, XP bar, Credits,
   Prestige and the Daily Vault with 7 day tiles (100 … 400). Today's tile has a gold outline.
3. Click **Open today's vault**: a toast says "+100 Credits", Credits go up, the button changes to
   "Opens again in …", the tile gets a tick and the gold dot goes away. Clicking again
   (or rejoining) stays refused until the UTC day changes (6 PM Central).
4. Stay in a room: every 2 minutes you get 10 XP (15 at a table). The XP bar fills. Level 2 needs
   100 XP, and a toast says "Level up!".
5. Click your own avatar to open your profile card. A rank chip like "Newcomer · Lv 1"
   is next to Host/You, and other players see the same.
6. Rejoin (or go to the Lounge): Credits, level and the vault state are still there.

## Needs live or real-time testing
- The streak across real days (day 2 pays 125; skipping a day resets to day 1).
- The House Allowance once per 24 h across servers.
- Prestige (levels 25/50/75/100) is covered by unit tests only.
