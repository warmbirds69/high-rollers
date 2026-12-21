# Layout update test checklist (reference-style screen)

Sync and publish **both** places first (Lounge: `rojo serve lounge.project.json`, port 34872;
Room: `rojo serve room.project.json --port 34873`). Send a screenshot for each 📸.

## Lounge 📸
- Top bar, left of the screen: **Servers** (with a server icon), a **chat** bubble and the
  **player count**. Top right: a **gear** (Settings).
- Roblox's own chat window and player list are gone; our **chat column** is on the right.
- The **Games** browser opens by itself when you arrive. **Servers** opens and closes it,
  and the Servers button turns purple while it is open.
- Type in the chat box at the bottom right and press Enter: your message appears with your
  headshot, name and time. A second message within 2 minutes joins the same group.
  Press **/** anywhere to jump to the chat box. The chat bubble button hides and shows chat.
- Left rail: **+** (Create a room) and **lock** (Join with a code).

## Room 📸
- Top centre: the room name in quotes, then *Code XXXXXX · Host seat · 1/9 at the table ·
  0/16 watching*, then **Leave**, **Back to audience** / **Take a table seat**, and the
  host pill (headshot, crown, name).
- Bottom centre: a round headshot for everyone at the table, with a name tag above (gold for
  the host) and the seat number below. Your own ring is purple, the host's is gold.
- **Servers** works inside a room too. Your current room shows **You're here**.
- The bottom seat bar from before is gone.

## Two players (Studio: Test > Clients and Servers > 2)
- Player2 takes a table seat: both windows show a second headshot at the bottom.
- A chat message from one window appears in the other with the right name.
