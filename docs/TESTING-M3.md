# Milestone 3 test checklist: create and join rooms

Rooms are separate servers of the Room place. Roblox only lets players move between places
in the **published** game, so most of this test is played in the Roblox app with your own
account. Studio is used first to sync and publish both places. Send a screenshot for each
step marked 📸.

## 0. Get the code and publish both places

1. PowerShell, in your `high-rollers` folder: `git pull`.
2. **Lounge place:** open it in Studio. In PowerShell: `rojo serve lounge.project.json`
   (port 34872). Rojo plugin: set the port to **34872**, **Connect**. Then
   **File > Publish to Roblox**. Stop Rojo with **Ctrl+C**.
3. **Room place:** open it in Studio. In PowerShell: `rojo serve room.project.json --port 34873`.
   Rojo plugin: port **34873**, **Connect**. In the Explorer, check **ServerScriptService** has
   only **Common** and **Room** (delete a **Lounge** folder if one is there). Then
   **File > Publish to Roblox**.

Both places must be published every time the code changes, because the live game runs the
published versions.

## 1. Studio check (Lounge) 📸

Open the Lounge place, Play.

- The left rail has two new buttons: **+** (Create a room) and a **lock** (Join with a code).
- **+** opens *Create a room*: a name box with a counter (0/60), **Room: The Gold Room**, a
  **Private room** switch and a gold **Create room** button. The button stays disabled until
  the name has 3 characters.
- Type a name and press **Create room**. In Studio the red message says this only works in
  the published game. That is expected: Studio cannot open new servers.
- The lock button opens *Join with a code*. **Join room** stays disabled until you type 6
  letters and numbers.

## 2. Live: create a room 📸

1. Close Studio's Play. Go to the game page in your browser:
   `https://www.roblox.com/games/99768552237245` and press **Play**.
2. In the Lounge press **+**, type a room name, leave Private off, press **Create room**.
3. The button says *Creating*, then *Taking you there*, then the Roblox loading screen.
4. You arrive in the Gold Room **in the gold host seat**. The top bar shows a second pill:
   **your room name | Code XXXXXX**. Screenshot this.

## 3. Live: leave 📸

- In the seat bar press the red **Leave** button. You go back to the Lounge.
- Press the lock button, type the code you saw, press **Join room**. Because you were the
  only one there, the room has closed: *"No open room has that code. It may have closed."*
  That is correct.

## 4. Live: name filter and private

- Create a room with a name Roblox would block. You get *"That name isn't allowed."* and stay
  in the Lounge.
- Create a room with **Private room** on. In the room the top bar pill shows a **lock** icon.

## 5. Needs a second account (later)

- While you are in your room, a second account (a friend, or an alt on another device) joins
  from the Lounge with your code and lands in the audience. You stay host.
- A wrong or old code shows the "No open room" message.

## What is not in this milestone

- The room browser (Milestone 4). Public and private rooms are both joinable by code until then.
- Host handover when the host leaves (the host seat stays theirs while the room is open).
