# Milestone 1 test checklist

Run these in Studio after syncing. Each step says what you should see. Send a screenshot
for every step marked 📸 so we both have proof before Milestone 2 starts.

## 0. One-time preparation

1. **Upload the icon atlas** (one image holds every icon).
   1. In Studio (with the Lounge place open): **View** tab > **Asset Manager**.
   2. In Asset Manager click the **Import** button (upload arrow) and pick
      `Documents\high-rollers\assets\icons\atlas.png`. Confirm the upload.
   3. Open the **Images** folder in Asset Manager, right-click **atlas** > **Copy Asset ID**.
   4. Paste that number to Claude. (Use the ID from Asset Manager: a Decal's page id is a
      different number and will not work.)
2. **Temporary floor (Lounge only).** The Lounge environment arrives later. So your
   character does not fall forever: Home > Part, set Size `200, 1, 200`, Position
   `0, -0.5, 0`, Anchored on, Color near black, name it `DevFloor`. Publish.

## 1. Sync and start

1. Open the **Lounge** place. Terminal: `rojo serve lounge.project.json`. Plugins > Rojo > Connect.
2. Press **Play**. Output shows `[HR:Boot] Lounge server started with 1 services` and no red errors.

## 2. Top bar 📸

- One dark pill appears in Roblox's top row, right of the Roblox buttons:
  **[gear | people icon, 1]**. There is no menu or mic icon of ours: those are Roblox's.
- Hover each part: tooltips "Settings" and "Players in this server".
- Open the UI Gallery (F8). The scene and the left rail dim, but the pill stays bright, like Roblox's buttons.

## 3. Settings panel 📸

- Click the gear. The scene dims softly (still visible) and the Settings panel rises in.
- **Interface size** 125%: every panel and the rail grow. 90%: they shrink. The top bar never grows past 100%.
- The Voice row shows your voice status (unavailable in Studio is normal).
- **Reduce motion** on: closing and reopening the panel is instant, no fade.
- Close three ways: the X, clicking the dimmed area, gamepad B.

## 4. UI Gallery 📸 (one screenshot per tab)

Press **F8** (or the grid button in the left rail).
- **Controls:** four button variants; Disabled is faded and ignores clicks; "Press to load"
  spins for 2 s; Bell badge counts up per click; search echo updates 0.25 s after typing;
  language dropdown opens below itself, shows a gold check on the current option, closes
  on outside click; Tabs underline slides.
- **Identity:** your own headshot at 5 sizes; crown on the host avatar, shield + muted mic
  on the co-host; chips in 4 tones; removable chips disappear, Reset brings them back.
- **Feedback:** three toasts stack at top centre and fade after 3 s; skeleton shimmers;
  list rows highlight on hover and toast when pressed.
- **Checks:** shows your resolution, breakpoint and UI scale; icon atlas "Uploaded".

## 5. Remote safety (two players) 📸

1. Test > **Clients and Servers**, 2 players, Start.
2. Both clients show **2** in the players pill.
3. On client 1, Gallery > Checks > **Send 20 valid updates at once**:
   expect **Accepted 5 · Dropped 15**, reason "rate limited".
4. Wait 6 seconds, **Reset counts**, then **Send 6 malformed requests**:
   expect **Accepted 0 · Dropped 6**.
5. Server Output shows `[HR:Net] dropped Settings_Update from Player1 ...` lines (first 5,
   then every 50th) and **no red errors**.
6. Change Interface size on client 1: client 2 does not change.

## 6. Screen sizes 📸 (one per size)

Test > **Device** emulator. Check 1920x1080, an iPad, and an iPhone in landscape:
nothing clipped or overlapping, text readable, the Settings panel and Gallery fit on screen.

## 7. Room place

Open the **Room** place, `rojo serve room.project.json --port 34873`, set the plugin port to
34873, Connect, Play. Output shows `[HR:Boot] Room server started with 1 services`. The same
top bar and settings work.

## 8. Controller (if you have one)

With a gamepad connected, press the **\\** key or the gamepad's select button to enter UI
navigation. Every Gallery control can be reached, focused controls get a gold ring, A
activates, B closes the panel.
