# Putting the Robux shop on sale

The shop has two passes:
- **VIP** (id 2133358512, already in `Config/Passes.luau`). The shop shows "Coming soon" until you
  put it on sale on Roblox (step 4), because Roblox only lets the game's owner do that.
- **Pictures** (post Roblox pictures in chat and in comments). It exists on Roblox (id 2133217495), but
  the id is left out of `Config/Passes.luau` on purpose until the new age rating is in. Until then
  it is hidden in the live game and nobody can post pictures. Taking it off sale isn't enough:
  anyone who already owns it could still post.

## Before the Pictures pass goes live

Roblox calls this "media sharing", and games that have it are only open to players aged 16 and up.
Before you publish with the pass switched on, open Creator Hub > HIGH ROLLERS > the content
maturity questionnaire and answer **yes** to media sharing. Leaving it out can get the game
taken down. See https://create.roblox.com/docs/production/promotion/content-maturity

## Creating a pass

Suggested price for VIP: **399 Robux**. You can change it on Roblox at any time; the shop always shows Roblox's price.

Do this once:
1. Open https://create.roblox.com and click **Creations**, then **HIGH ROLLERS**.
2. In the left menu open **Monetization**, then **Passes**, and click **Create pass**.
3. Upload a picture (512 x 512 or smaller), type the name and a description, and click
   **Create pass**.
4. Open the pass, find its sales settings, put it on sale and type the price.
5. Back on the Passes page, hover over the pass, click the **...** button and pick **Copy Asset ID**.
6. Send that number to Claude. It goes into
   `src/shared/Config/Passes.luau` as `passId`.

Then publish both places (Lounge and Room).

Leave Roblox's own "Free Trials" setting off or on as you like: a trial works for one visit, and
nothing from a pass is saved, so it can't be kept afterwards.

Rules this follows: Robux only buys these fixed looks and posting pictures. It never buys chips or Credits, and
nothing is random.
