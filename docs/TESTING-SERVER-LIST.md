# The server list: how to test

## What changed
- **Servers** (top bar) and **Join a room** (menu) open the list of open servers straight away. The "Lounge Talk" step is gone.
- Each server is a wide card: the room's picture, the host, the server's name, a few faces of who is inside, and a Join box with the player count.
- Tags on top: the host's language, the game being played (or "Just chatting") and the room.
- A red **NEW** star shows for the first 15 minutes after a server opens.
- **Players from** counts players per country. Only totals are sent, never who is from where, and it appears once two or more people are in the server.
- Search by server name or host. Two filters: what is going on (new, chatting, a game, a room) and the host's language.

Each room reports itself, so publish **both** places. A room still running the old version shows no language, faces or flags until it closes.

## Live test (published game; the list needs real rooms)
- [ ] Create a public server. From another account, open Servers: the card is there with NEW, the picture of its room and 1 / 50.
- [ ] Join from that card. Within a few seconds of both being inside, a third view of the list shows the second face and the countries.
- [ ] Start a game: the tag changes from "Just chatting" to the game's name.
- [ ] Search part of the server's name, then the host's name. Pick filters that do and don't match; "Show all servers" clears them.
- [ ] In your own server, its card says "YOU'RE HERE".
- [ ] After 15 minutes the NEW star is gone.
