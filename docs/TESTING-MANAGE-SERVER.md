# Testing the map picker and Manage server

Creating a room is in both places, so sync, test and publish the Lounge and the Room:

    cd $HOME\Documents\high-rollers; git pull; rojo serve lounge.project.json
    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

Only maps listed in `Config/Environments` (`order`) can be picked, and their models must be in
ServerStorage/Maps. With one map in the list, Create a room shows no picker.

## Who can do what

| | Host | Mod | Everyone else |
| --- | --- | --- | --- |
| See the **Manage** button (left side) | yes | yes | no |
| Change the map | yes | yes | no |
| Play Game, Players and seats | yes | yes | no |
| Room name, private or public | yes | no | no |

## Checklist
1. **Create a room**: pick a map. The big picture follows it, and the room opens in that map.
2. As the host, press **Manage**, pick another map and press **Change map**. Everyone's view is
   covered for about two seconds, then the room is in the new map. Nobody loses their seat, and
   chairs, auras and chips from the shop are still there. Chat says who moved the room.
3. Start a table game, then pick another map: the button says **Change after this game**, and the
   map waits. **Stay here** (pick the map you are in) calls it off. Otherwise it changes about five
   seconds after the game ends.
4. Make someone a mod: **Manage** shows up for them, without the room name and private switch.
   Take mod away and it goes, with the panel if it was open.
5. As the host, change the room's name: the bar at the top follows for everyone.
6. Switch **Private room** on: the room leaves the Servers list, and the code still works.

## Only in the published game
- The picked map in a newly created room, the new name and private in the Servers list, and
  coming back by code to a room whose map was changed.
- Room names go through Roblox's text filter, which does nothing in Studio.
