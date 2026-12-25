# Testing mods and raised hands

Sync the Room in PowerShell, then Rojo > Connect in Studio:

    cd $HOME\Documents\high-rollers; git pull; rojo serve room.project.json --port 34873

Use **Test > Clients and Servers** with 3 players. The first one in is the host.

## Who can do what

| | Host | Mod | Everyone else |
| --- | --- | --- | --- |
| Quick seat, Unseat, Change seat for themselves | yes | yes | no |
| Seat, unseat or move someone else | yes | yes, not the host | no |
| Mute voice, mute chat | yes | yes, not the host | no |
| Pick the table's game | yes | yes | no |
| Make or remove a mod, remove from the room | yes | no | no |
| Raise a hand | no need | no need | yes, in the audience |

## Checklist
1. As a player in the audience, the room bar shows **Raise hand** where Quick seat was. Press it:
   it turns into **Lower hand**, and the players button gets a red number on every screen.
2. Raise a second player's hand. Open the players button: both are at the front of the audience,
   the one who waited longest first, each with a hand and a running clock.
3. As the host, click a waiting player and press **Quick seat**. They get a green "seated" pop-up,
   leave the line, and the red number goes down. **Unseat** on the same card gives a red one.
4. **•••** > **Make mod**: they get a blue shield pop-up and a blue shield on their picture, and the
   seat buttons show up for them. On another player's card they see MOD CONTROLS without Make mod
   and Remove from room. On the host's card they see none.
5. Unseat someone who is playing a table game: a bot plays on for them.
6. Close the host's window: the first mod gets the crown pop-up and is host. With no mods it goes
   to whoever has been in the room longest.

## Only in the published game
- The room's creator is host again when they come back in with the code.
