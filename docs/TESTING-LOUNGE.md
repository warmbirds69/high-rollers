# The Lounge (black room + LED wall): how to test

## What changed
- The Lounge now has its own room: a small black room with gold trim, black leather sofas, and one huge LED wall.
- You can walk around the Lounge and sit on the sofas. Rooms still seat you straight away, with no walking.
- The LED wall shows:
  - Left: a leaderboard that switches every 10 seconds between "Top hosts" (rooms created) and "Most time in the club".
  - Right: "LIVE SERVERS", the busiest open rooms, each with a Join button.
  - Bottom: a gold-framed ticker scrolling the top 3 of each board and the live rooms.
- The Servers browser no longer pops open when you arrive. Use the Servers button at the top left.
- Leaderboards fill from saved profiles. Your numbers are sent after each autosave (every 60 s) or when you leave. The wall reads them once a minute.
- With "Reduced motion" on in Settings, the ticker stays still.

## Sync (Lounge place)
1. Open the Lounge (Creator Hub > HIGH ROLLERS > Places > Lounge > Edit in Studio).
2. In a terminal: `taskkill /IM rojo.exe /F`, then `cd Documents\high-rollers`, then `git pull`, then `rojo serve lounge.project.json`.
3. Studio: Rojo plugin > Connect. Workspace should now have a model called **Lounge**.
4. If anything else is left in Workspace from before (an old floor, a GoldRoom), delete it. Keep Camera and Terrain.
5. Command Bar: `print(game.PlaceId)` must print 99768552237245. Then File > Publish to Roblox.
6. The Room place also changed slightly (it records leaderboard numbers), so sync and publish it as well: `rojo serve room.project.json`, PlaceId 133179100953198.

## Studio test (Play, solo)
- [ ] You spawn at the back of the black room, facing the LED wall.
- [ ] WASD walks and Space jumps. You can sit on a sofa and get up again.
- [ ] The wall shows HIGH ROLLERS, a leaderboard card, a LIVE SERVERS card and a scrolling ticker at the bottom.
- [ ] The leaderboard title switches every 10 seconds (1 / 2, then 2 / 2).
- [ ] With no rooms open, the server card says "No rooms are open right now..."
- [ ] Stay at least 1 minute, stop, then press Play again and wait up to 1 minute. You should appear on "Most time in the club".
- [ ] Settings > Reduced motion on: the ticker stops moving.

## Live test (published game)
- [ ] Create a room from Servers. Back in the Lounge (from another account or a friend), the room shows on the wall with its player count.
- [ ] Press Join on the wall: it takes you into that room.
- [ ] After creating a room and waiting a minute, you show on "Top hosts".
