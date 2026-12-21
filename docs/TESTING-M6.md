# Milestone 6: voice, chat moderation and host tools, how to test

## What M6 adds
- **Room voice** on Roblox voice chat (audio API). Everyone in a room hears everyone
  at the same volume, like a call, wherever they sit. Roblox still decides who can use
  voice (age/eligibility, opt-in, their mute button).
- **Speaking ring**: a green ring on seat pictures (and the host picture in the top bar)
  while someone talks; a mic-off badge when they're muted.
- **Mute for me**: on anyone's profile card, so only you stop hearing them.
- **Host controls** on a player's profile card (host only, in rooms):
  Mute chat / Unmute chat, Mute voice / Unmute voice, To audience, Remove (tap twice).
  The player gets a notice. A removed player goes back to the Lounge and can't come
  back into that room while it's open.
- Chat mute uses Roblox's own chat permission (TextSource.CanSend), so muted players
  simply can't send; their chat shows "The host muted you in chat."
- Reporting stays Roblox's own: Esc > Report (the card says so).

## One-time setup
1. **Turn on voice for the experience**: Studio > File > Experience Settings >
   **Communication** > turn on **Microphone** (voice chat) > Save.
2. After syncing with Rojo, click **VoiceChatService** in the Explorer and check its
   Properties: **EnableDefaultVoice = off** and **UseAudioApi = Enabled**. If Rojo
   couldn't set them, set them by hand, then publish. (If they stay on default, voice
   still works, but voices fade with distance and "Mute for me" is hidden.)

## Studio checklist (2 players)
Voice doesn't run in Studio tests, but every host tool does.
1. Test tab > Clients and Servers: **2 players** > Start (Room place).
2. Player1 is the host (first joiner). In Player1's window, click Player2's name in
   chat or their seat picture.
3. The card shows **HOST CONTROLS**. Press **Mute chat**: Player2 gets a notice, and
   when Player2 types, chat says "The host muted you in chat." Press **Unmute chat**,
   and Player2 can type again.
4. If Player2 is at the table, press **To audience**: they move to the audience and
   their card's button greys out.
5. Press **Remove** twice: Player2 is sent out (in Studio they're kicked, live they
   go to the Lounge).
6. In Player2's window, open Player1's card: there are no host controls (not host).

## Live checklist (needs voice-enabled accounts)
- Two voice players in a room: both hear each other at the same volume.
- The green ring shows on the speaker's seat picture while talking.
- Roblox mic mute shows the mic-off badge.
- **Mute for me** silences only that player, only for you.
- Host **Mute voice**: nobody hears them; the badge shows for everyone.
