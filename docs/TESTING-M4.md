# Milestone 4 test checklist: the room browser

Game first, room second: **Browse** shows games with live counts, a game shows its public
rooms, busiest first. Send a screenshot for each step marked 📸.

## 0. Get the code and publish both places

Same as Milestone 3: `git pull` (second PowerShell window), then sync and **Publish** the
Lounge place (`lounge.project.json`, port 34872) and the Room place
(`room.project.json --port 34873`). The live game only runs published versions.

## 1. Studio check (Lounge) 📸

Open the Lounge place and Play.

- The left rail now starts with a **server** icon: *Browse games and rooms*.
- It opens **Games** with a **Lounge Talk** card. After a second the card shows
  **0 rooms · 0 playing** on the right. (If it shows "Couldn't load live counts", send me
  a screenshot of the Output.)
- Click the card. **Lounge Talk** opens with a back arrow, a search box, and the empty state
  *"No open rooms yet"* with a **Create a room** button.
- **Create a room** opens the create panel. The back arrow on the rooms screen returns to Games.

## 2. Live: your room appears in the browser 📸

Rooms are listed while someone is in them, so this needs you in a room and the browser open
somewhere else. With one account, do it in this order:

1. Play the live game, create a **public** room (Private off). You arrive in the room.
2. Wait about 30 seconds, press **Leave**. Back in the Lounge open **Browse > Lounge Talk**.
   Your room is usually **already gone**, because rooms close when the last person leaves.
   That is correct.

To actually see a live room in the list you need two accounts (or a friend):

- Account A creates a public room and stays in it.
- Account B opens **Browse > Lounge Talk** in the Lounge: the room is listed with A's avatar
  (gold ring, crown), the room name, *@A · The Gold Room*, **1/25**, and a gold **Join**.
  Screenshot this.
- B presses **Join**: B lands in the room's audience. Within a few seconds the counts in
  the browser (for anyone else still in the Lounge) change to **2/25**.
- Type part of the room name in the search box: only matching rooms stay.
- A **private** room never appears in the list.

## What is not in this milestone

- Friends' rooms, invites and favourites (Milestone 12).
- Room categories and filters beyond search (later, with more games).
