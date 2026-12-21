# Milestone 7: shared speaker camera, how to test

## What changed
- The server now decides where the camera points, so everyone in a room sees the same shot.
- Each player's own game measures how loud they are talking and tells the server (only while their mic is on).
- Shot rules: a shot is held at least 3 seconds. If two people talk over each other, it switches after 6 seconds. After 3 seconds of quiet, it goes back to the room view.
- Fallback without voice: when someone sends a chat message, the camera cuts to them.
- New setting: Settings > "Camera follows speakers". Turn it off to keep the fixed room view. It is saved in your profile.

## Sync
1. Open the Room place (Creator Hub > HIGH ROLLERS > Places > Room > Edit in Studio).
2. Run `taskkill /IM rojo.exe /F` in a terminal, then `rojo serve room.project.json` from the high-rollers folder.
3. In Studio, Rojo plugin > Connect.
4. Command Bar: `print(game.PlaceId)` must print 133179100953198. Then File > Publish to Roblox.
5. Repeat for the Lounge (`rojo serve lounge.project.json`, PlaceId 99768552237245), because the settings panel changed there too.

## Studio test (Test tab > Clients and Servers > 2 players)
- [ ] Player 1 types a chat message: both windows cut to player 1 for about 3 seconds, then return to the room view.
- [ ] Player 2 chats right after: the camera stays on player 1 until 3 seconds have passed, then moves to player 2.
- [ ] Player 2 opens Settings, turns off "Camera follows speakers": player 2's view stays on the room; player 1's still follows.
- [ ] Rejoin: the setting is still off.

## Needs real accounts in the live game
- Voice cuts: two voice-enabled accounts talking. The camera should follow the loudest talker on both screens.
- A muted mic should never get the camera.
