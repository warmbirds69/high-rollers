# Milestone 5: player data, how to test

## What M5 adds
- **Saved profile** for every player (DataStore `HR_Profiles_v1`, key `u_<UserId>`):
  member since, time played, visits, rooms created, rooms visited, and your settings
  (Interface Size, Reduce motion).
- **Session lock**: only one server can own your profile at a time. When you teleport
  from the Lounge to a room, the room waits up to about 20 seconds for the Lounge to
  finish saving, so nothing gets overwritten.
- **Autosave** every 60 seconds, a final save when you leave, and a save for everyone
  when a server shuts down.
- **Safe failure**: if saving can't work (Studio without API access, a Roblox outage, or
  data from a newer game version), you get a notice and that server never writes your
  data, so saved progress can't be damaged.
- **Profile card**: click a name or picture in chat, a seat picture at the bottom, or the
  host picture in the room bar. It shows saved stats plus Roblox's own Add friend,
  View avatar and Block. Reporting stays in the Roblox menu (Esc > Report).

## Before testing in Studio (one time)
1. Open the Lounge place in Studio.
2. **Home > Game Settings > Security**.
3. Turn on **Enable Studio Access to API Services**, then **Save**.
4. Do the same in the Room place.

Without this, you'll see "Saving is off in Studio". Everything still works, it just
isn't saved.

## Studio checklist (one player)
1. Sync with Rojo and press **Play**.
2. In Output, look for `[HR:Data] <you>: profile Saved (visit 1)`.
3. Click your own name in the chat. The card shows Member since (this month),
   Time played, Rooms created 0, and Rooms visited 0 (Lounge) or 1 (Room).
4. Open Settings, change **Interface Size**, then press **Stop**.
5. Press **Play** again. Interface Size should be what you picked (it was saved).
6. Wait a minute, then open your card again. Time played has gone up.

## Live checklist (after publishing both places)
1. Join the game, open Settings, and change Interface Size.
2. Create a room. When you arrive, your Interface Size is the same.
3. Click your picture in the bottom seat row. **Rooms created** has gone up by 1
   and **Rooms visited** too.
4. Press **Leave** to go back to the Lounge, then open your card from chat. The numbers
   are still there.
5. Leave the game, rejoin later, and check that the numbers are kept.

## Needs a second real account
- Clicking another player's name: their stats, plus **Add friend** (Roblox prompt),
  **View avatar** and **Block**.
- A friend's card shows **Friends** instead of Add friend.
