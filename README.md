# BubbleZoom

Hold or toggle any key to show a circle or box zoom bubble, placed anywhere on your screen.
It uses the built-in Windows Magnification API (the same one Windows Magnifier uses),
so nothing is injected into any game or app.

![All shapes](screenshots/all_shapes.png)

![Settings window](screenshots/settings_window.png)

![Outlines](screenshots/settings_outlines.png)

## Scripts

| Script | What it does |
|---|---|
| `BubbleZoom.ahk` | Zoom bubble in the center: circle or box, adjustable size and zoom |
| `CenterZoom.ahk` | Zooms the whole screen around the center |

## Setup

1. Install [AutoHotkey v2](https://www.autohotkey.com/) (64-bit).
2. Double-click `BubbleZoom.ahk`.
3. Set your game to **Borderless Windowed** (exclusive fullscreen ignores the magnifier).

## Controls (BubbleZoom)

| Key | Action |
|---|---|
| Your zoom key (default mouse side button) | Show bubble (hold or toggle, your choice) |
| Scroll wheel (while bubble is showing) | Zoom in / out |
| F9 / F8 | Zoom in / out (1.25x to 6x) |
| F7 / F6 | Bubble bigger / smaller (100 to 1000 px) |
| F5 | Cycle shape: circle / box / rectangle / hexagon / star / Star of David / heart |
| F4 | Open settings window (or tray icon → Settings) |
| F10 | Quit |

### Settings window (F4)

- Zoom level and bubble size sliders
- Shape: circle, box, rectangle, hexagon, star, Star of David or heart
- **Bubble appears at** X / Y: where the bubble shows on screen
- **Zooms in from** X / Y: the spot it magnifies (default: screen center / crosshair)
- While the settings window is open, a **blue outline** shows where the bubble appears and a **red outline** shows the area it zooms in from
- Each position has **Pick on screen** (click a spot) and **Center**; **Center both** resets both
- Zoom key: **Change key...** then press any keyboard key or mouse button (Esc cancels)
- Hold to zoom, or toggle on / off

All settings are saved to `BubbleZoom.ini` and restored next launch.
Defaults (`ZOOM`, `SIZE`, `SHAPE`, `HOLD_KEY`) are at the top of the script.

## Notes

- This is pixel zoom, not a real FOV change, so the image gets softer at high zoom.
- If the bubble is black or frozen, switch the game to borderless windowed.
- Check the rules of any online game before using screen tools in it. Some games
  treat zoom overlays as an unfair advantage even when nothing is injected.

## Screenshots

The images in `screenshots/` are mockups that show how the bubble looks. They were not captured in a real game.
