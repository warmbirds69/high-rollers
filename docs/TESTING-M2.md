# Milestone 2 test checklist: The Gold Room

In a room, players never walk. You are seated the moment you join, the camera stays on the
fixed room view, and you move with the seat bar or by tapping a free chair. The server
decides every move. Send a screenshot for each step marked 📸.

## 0. One-time preparation (Room place)

1. Get the new code: in PowerShell, in your `high-rollers` folder, run `git pull`.
2. In Studio open the **Room** place (File > Open from Roblox, or from the Start page).
3. In the **Explorer**, under **Workspace**, delete anything from the template that is not
   `Camera`, `Terrain` or `GoldRoom`: usually **Baseplate** and **SpawnLocation** (a
   template SpawnLocation sits in the middle of the table otherwise). `GoldRoom` appears
   after step 4; if it is already there, leave it.
4. Start Rojo for the Room place, exactly as in Milestone 1 step 7:
   `rojo serve room.project.json --port 34873`, plugin port 34873, **Connect**.
   You should now see **GoldRoom** under Workspace, and the room in the editor view.
5. **File > Publish to Roblox** so the live Room place has the map too.

## 1. Boot 📸 (Output window)

Press **Play**. The Output shows, with no red errors:

- `[HR:Boot] ids verified: universe 10791992994, Room place 109220978883093`
- `[HR:Room] The Gold Room: 9 table seats, 16 audience spots`
- `[HR:Room] Studio: <your name> is the host for this test`
- `[HR:Boot] Room server started with 3 services`

## 2. Seated on join 📸

- Straight away you are sitting in the **gold host chair**, the middle seat facing the
  dealer's side. You never stand or walk.
- The camera shows the whole room from above the dealer's side: the table with its purple
  felt and card spots, the chairs, and the two audience rows behind the host seat.
- **W A S D**, **Space**, right-drag and the mouse wheel do nothing. The camera never moves.
- The seat bar at the bottom shows **[crown] Host seat | 1/9 | 0/16 | Back to audience**.

## 3. Moving

- Press **Back to audience**. The button shows loading, then you are in the front audience
  row. The bar shows **Audience 1 | 0/9 | 1/16 | Take a table seat**.
- Press **Take a table seat**. You go back to the host seat (the host always gets it first).
- Hover a free chair: the cursor turns into a hand. Click it: you move into that chair.
  Your old chair's hand cursor returns.
- Esc > **Reset Character**. You respawn straight back in the same seat.

## 4. Three players 📸 (the most important test)

Test tab > **Clients and Servers** > choose **3** players > **Start**. Three player windows
open, plus a server window.

- Player1 is the host (host seat). Player2 and Player3 are in Audience 1 and 2.
- Every window shows the same counts: **1/9** and **2/16**.
- Player2 clicks any free table chair. Player2 moves there, the bar says which seat
  (for example **Seat 3**), and all windows show **2/9** and **1/16**.
- Player3 clicks the same chair as Player2. No hand cursor appears, and if the click lands it
  shows *"Someone just took that seat."* Player3 doesn't move.
- Player3 clicks the gold **host** chair. Toast: *"That seat is the host's."*
- Player3 presses **Take a table seat**. They get a free seat that is not the host's.
- Close Player2's window. In the other windows Player2's chair empties and the counts drop.
- Press **Cleanup** in the Test tab when done.

## 5. Lounge is unchanged

Open the Lounge place and Play: no seat bar, the normal camera, and you can still walk on the
DevFloor. The top bar and Settings work as before.

## 6. Devices 📸

In the Room place, Test > **Device**: try an iPad and an iPhone (landscape). The whole table
and both audience rows stay in view, and the seat bar fits on one line without clipping.

## 7. The look 📸

Send one screenshot of the room view and tell me anything you'd like changed: colours,
lighting, chair style, room size or camera angle. All of it is in
`tools/maps/gold-room.luau`, so changes are quick.

## What still needs real accounts later

- Seat sync on a live server with real players (the Studio test covers the logic).
- The host seat on live servers stays locked until Milestone 3 gives rooms an owner.
