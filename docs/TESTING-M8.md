# Milestone 8: social identity (speaking borders, frames, titles), how to test

## What changed
- New **Customize** button on your own profile card. Click your own picture, or yourself in the Players panel, to open the card.
- There are three tabs:
  - **Speaking borders:** the halo colour around your picture while you talk.
  - **Profile frames:** the ring around your picture on profile cards and in the Players panel.
  - **Titles:** shown next to your @name on your profile card.
- Everything is earned from real stats, and nothing is bought. Locked items show what unlocks them and your progress, for example "Host 3 rooms · 1/3".
- Your choice is saved in your profile, and everyone in the server sees it straight away.

| Item | Unlock |
| --- | --- |
| Classic Green border, Plain frame, No title | Everyone |
| Gold Leaf border | Host 3 rooms |
| Velvet Violet border | Visit 5 times |
| Ivory border | 5 hours in the club |
| Rose border | Join 15 rooms |
| Royal border (gold to purple) | Host 15 rooms |
| Gilded frame | Visit 3 times |
| Velvet frame | 10 hours |
| Ivory Gold frame | Join 25 rooms |
| High Roller frame (gold to purple) | Host 10 rooms |
| Founding Member title | First visit before 1 March 2027 |
| The Host title | Host 5 rooms |
| Familiar Face title | Visit 10 times |
| Socialite title | Join 20 rooms |
| Night Owl title | 25 hours |

## Sync
Run `git pull`, then sync and publish **both** places as usual (Lounge on 99768552237245, Room on 133179100953198). Studio needs "Enable Studio Access to API Services" on, so the profile can load.

## Studio test (Play, solo, in the Lounge)
- [ ] Open the Players panel (top bar), click yourself, then **Customize**.
- [ ] Each tab lists its items. Locked ones show a lock and your progress. Equipped shows a gold tick.
- [ ] Equip the Founding Member title. Your card shows "@name · Founding Member" in gold.
- [ ] Equip a frame you've unlocked (Gilded if you have 3 visits). The ring on your card and in the Players panel changes.
- [ ] Stop, Play again: your choices are still equipped.

## Studio test (Room place, Clients and Servers, 2 players)
- [ ] Player 1 equips a border. When player 1 talks (or in Studio, when the halo shows), the halo is that colour on player 2's screen too.

## Needs real accounts
- Voice halos in custom colours while talking, seen by others in the live game.
