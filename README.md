# CrosshairZoom

A crosshair overlay and a zoom bubble for Windows, in one app.

- **Crosshair overlay**: 8 shapes or your own uploaded image, any color, outline, center dot, rotation, opacity, and position. You get 10 profiles you can switch between with hotkeys.
- **Zoom bubble**: hold or toggle any key to show a circle, box, rectangle, hexagon, star, Star of David or heart "scope". You choose where it appears and which spot it zooms in from.

Both are separate windows drawn on top of your screen with the Windows Magnification API and GDI+. Nothing is injected into any game.

One window with a tab panel at the top lets you switch between **Crosshair** and **Zoom**.

![Crosshair tab](screenshots/crosshair_in_game.png)

![Crosshair styles](screenshots/crosshair_styles.png)

![Zoom bubble shapes](screenshots/all_shapes.png)

## Download (no install needed)

`CrosshairZoom.exe` is a single file that runs with nothing else installed. Settings are saved next to it in `CrosshairZoom.ini`.

There are two ways to get it:

- **From GitHub:** push this repo to GitHub. The included workflow (`.github/workflows/build.yml`) builds the .exe automatically. Open **Actions → latest run → Artifacts → CrosshairZoom** to download it. If you push a tag like `v1.0.0`, the .exe is also attached to a Release.
- **On your own PC:** install AutoHotkey v2, open **AutoHotkey Dash → Compile**, choose `CrosshairZoom.ahk`, and click **Convert**. After that you can uninstall AutoHotkey, and the .exe keeps working.

Windows SmartScreen may warn about a new unsigned .exe. Click **More info → Run anyway**.

## Setup (running the script directly)

1. Install [AutoHotkey v2](https://www.autohotkey.com/) (64-bit).
2. Keep `CrosshairZoom.ahk` and `Crosshair.ahk` in the same folder.
3. Double-click `CrosshairZoom.ahk`.
4. Set your game to **Borderless Windowed**, because exclusive fullscreen draws over overlays.

## Hotkeys

| Key | Action |
|---|---|
| F2 (changeable) | Crosshair key: toggle, hold to show, or hold to hide |
| F3 | Open the app on the Crosshair tab |
| Ctrl+Alt+1 … 0 | Switch crosshair profile 1–10 |
| F4 | Open the app on the Zoom tab |
| Zoom key (default mouse side button) | Show zoom bubble (hold or toggle) |
| Scroll wheel (while bubble shows) | Zoom in / out |
| F9 / F8 | Zoom in / out |
| F7 / F6 | Bubble bigger / smaller |
| F5 | Cycle bubble shape |
| F10 | Quit |

You can also open the app from the tray icon.

## Crosshair tab (F3)

![Crosshair tab](screenshots/app_crosshair_tab.png)

- **Crosshair enabled**: the master on/off switch.
- **Crosshair key**: click **Change key...**, then press any key or mouse button (F2 by default). Choose **Toggle** (press for on/off), **Hold to show** (visible only while held), or **Hold to hide** (hidden while held, e.g. when you scope in).
- **Profiles 1–10**: each one has a name and saves its own settings. **Reset** sets the selected profile back to defaults.
- **Shape**: Cross, T-shape, X, Circle, Square, Triangle, Dot only, or Image.
- **Center dot**: works with any shape.
- **Color**: pick any color in the Windows color picker, or use one of the 8 quick swatches. You can also choose the **outline color**.
- **Sliders**: length, thickness, gap, outline, dot size, opacity, rotation, and image scale.
- **Custom image**: upload a PNG, JPG, GIF, BMP or ICO. It's copied into a `crosshairs` folder next to the script. A PNG with a transparent background works best.
- **Position offset**: X / Y from the screen center, and a **Center crosshair** button.

## Zoom tab (F4)

![Zoom tab](screenshots/app_zoom_tab.png)

![Outlines](screenshots/settings_outlines.png)

- **Zoom level and bubble size**: sliders.
- **Shape**: circle, box, rectangle, hexagon, star, Star of David, or heart.
- **Bubble appears at** X / Y: where the bubble shows on screen.
- **Zooms in from** X / Y: the spot it magnifies. The default is the screen center.
- **Outlines**: while the Zoom tab is open, a **blue outline** shows where the bubble will appear and a **red outline** shows the area it zooms in from.
- **Position buttons**: each position has **Pick on screen** and **Center**, and **Center both** resets both.
- **Zoom key**: click **Change key...**, then press any keyboard key or mouse button. Esc cancels.
- **Mode**: hold to zoom, or toggle on / off.

All settings are saved to `CrosshairZoom.ini` and restored the next time you launch. If you used the old `BubbleZoom.ini`, its settings are imported automatically.

## Notes

- The zoom is pixel zoom, not a real FOV change, so the image gets softer at high zoom.
- Use different keys for zoom and crosshair, and avoid F3–F10 because the app already uses them.
- Zoom and crosshair run at the same time. Use the tabs at the top of the window to switch between their settings.
- Check the rules of any online game before using overlays in it. Some games treat crosshair or zoom overlays as an unfair advantage, even when nothing is injected.
- `CenterZoom.ahk` is a separate, simpler script that zooms the whole screen around the center.

The screenshots are mockups that show how the app looks. They were not captured in a real game.
