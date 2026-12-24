# The menu screen (Lounge place): how to test

## What changed
- The Lounge no longer has a room to walk around in. When you join the game you get a menu screen.
- Behind the menu is the real Gold Room, with your own avatar sitting at the table. The camera drifts slowly.
- Left: **Create a room**, **Join a room** and **Enter a code**.
- Right: the busiest live rooms, each with a Join button. With no rooms open it offers to open the first one. The chat and players buttons are only shown inside rooms.
- Bottom: a strip that scrolls the top 10 by chips earned, the top 3 hosts, the top 3 by time in the club, and the live rooms. Only real players and rooms appear.
- Top chips counts every chip a player has ever earned. It fills as profiles are saved (every 60 s, or on leaving), so it starts empty and players appear as they play.
- "Reduce motion" in Settings stops the camera and the strip.

## Sync (Lounge place, then Room place)
1. Open the Lounge (Creator Hub > HIGH ROLLERS > Places > Lounge > Edit in Studio).
2. In PowerShell: `taskkill /IM rojo.exe /F; cd $HOME\Documents\high-rollers; git pull; rojo serve lounge.project.json`.
3. Studio: Rojo plugin > Connect. Workspace should now have a model called **GoldRoom**.
4. In Workspace, delete the old model called **Lounge**. (The game also removes it when it starts.)
5. Command Bar: `print(game.PlaceId)` must print 99768552237245. Then File > Publish to Roblox.
6. Do the same for the Room place, which records the chip numbers: `rojo serve room.project.json --port 34873`, PlaceId 133179100953198.

## Studio test (Play, solo)
- [ ] After the logo you see the menu, with your avatar at the table. You can't walk.
- [ ] Create a room, Join a room and Enter a code each open their panel.
- [ ] With no rooms open, the box on the right says "The tables are free".
- [ ] There is no chat or players button here; both are there inside a room.
- [ ] Create a room shows a picture of the Gold Room. Clicking or tapping outside the form keeps it open, with your text; the X closes it.
- [ ] Settings > Reduce motion: the camera and the strip stop.

## Live test (published game)
- [ ] Create a room: you arrive in it as host. Leave brings you back to the menu.
- [ ] From another account, the room shows on the right and Join takes you in.
- [ ] After earning chips and waiting a minute or two, you show under TOP CHIPS.
