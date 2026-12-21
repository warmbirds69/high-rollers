# Start here (Windows, first time)

Follow these in order. Text in `grey boxes` is typed exactly, then press **Enter**.

## A. Download the project (once)

1. Press the **Windows key**, type `PowerShell`, click **Windows PowerShell**.
2. Go to your Documents folder:
   `cd $HOME\Documents`
3. Download the project:
   `git clone https://github.com/warmbirds69/high-rollers.git`
   A browser window may ask you to sign in to GitHub. Sign in and click **Authorize**.
4. Go into the project folder:
   `cd high-rollers`

## B. Install the tools (once)

1. Install Rokit (skip if you already did):
   `Invoke-RestMethod https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1 | Invoke-Expression`
2. **Close PowerShell and open it again** (so Windows finds Rokit), then:
   `cd $HOME\Documents\high-rollers`
3. Install the project's tools:
   `rokit install`
   If it asks whether to trust a tool, type `y` and press Enter (for each one).
4. **Close Roblox Studio** if it is open, then install the Rojo plugin:
   `rojo plugin install`

## C. Every time you work: connect Studio to the code

1. Open PowerShell in the project folder:
   open **File Explorer**, go to **Documents > high-rollers**, click the address bar,
   type `powershell` and press Enter.
2. Start Rojo:
   `rojo serve lounge.project.json`
   Leave this window open. It should say Rojo is listening on port 34872.
3. Open **Roblox Studio**, go to **My Experiences**, open **HIGH ROLLERS**, and open the
   **Lounge** place (the start place).
4. Click the **Plugins** tab, then the **Rojo** button. In the Rojo window click **Connect**.
   - If Studio asks to allow Rojo to change scripts, click **Allow**.
   - If Rojo shows a list of changes, click **Accept**.
5. In the **Explorer** you now see `ReplicatedStorage > Shared`, `ServerScriptService >
   Common` and `Lounge`, and `StarterPlayer > StarterPlayerScripts > Client`.

## D. First-time setup inside Studio

1. **Floor** (so you don't fall): **Home** tab > **Part**. In **Properties** set
   Size `200, 1, 200`, Position `0, -0.5, 0`, tick **Anchored**, pick a dark Color,
   and rename it `DevFloor` (right-click > Rename in Explorer).
2. **Output window**: **View** tab > **Output** (this is where test messages appear).
3. **Save to Roblox**: **File > Publish to Roblox** (Alt+P).

## E. Test

1. Press **Play** (F5). In Output look for:
   `[HR:Boot] ids verified: universe 10791992994, Lounge place 99768552237245`
   and no red lines.
2. Continue with `docs/TESTING-M1.md`, section 2 onward.
3. Press **Stop** (Shift+F5) when done.

## Getting updates from Claude later

In PowerShell in the project folder: `git pull`
If Rojo is running and connected, Studio updates by itself.
