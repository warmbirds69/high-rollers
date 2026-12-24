# Putting the Robux shop on sale

The shop has one pass: **VIP** (id 2133358512, already in `Config/Passes.luau`). The shop shows
"Coming soon" until you put it on sale on Roblox (step 4), because Roblox only lets the game's owner do that.

Suggested price: **399 Robux**. You can change it on Roblox at any time; the shop always shows Roblox's price.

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

Rules this follows: Robux only buys these fixed looks. It never buys chips or Credits, and
nothing is random.
