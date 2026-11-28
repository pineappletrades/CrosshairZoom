# BubbleZoom

Hold a key to zoom into the center of your screen with a circle or box "scope" bubble.
It uses the built-in Windows Magnification API (the same one Windows Magnifier uses),
so nothing is injected into any game or app.

![Preview](screenshots/preview.png)

![Settings window](screenshots/settings_in_game.png)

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
| Hold mouse side button | Show zoom bubble |
| Scroll wheel (while holding) | Zoom in / out |
| F9 / F8 | Zoom in / out (1.25x to 6x) |
| F7 / F6 | Bubble bigger / smaller (100 to 1000 px) |
| F5 | Switch shape: circle / box |
| F4 | Open settings window (or tray icon → Settings) |
| F10 | Quit |

Your zoom, size and shape are saved to `BubbleZoom.ini` and restored next launch.
Defaults (`ZOOM`, `SIZE`, `SHAPE`, `HOLD_KEY`) are at the top of the script.

## Notes

- This is pixel zoom, not a real FOV change, so the image gets softer at high zoom.
- If the bubble is black or frozen, switch the game to borderless windowed.
- Check the rules of any online game before using screen tools in it. Some games
  treat zoom overlays as an unfair advantage even when nothing is injected.

## Screenshots

The images in `screenshots/` are mockups that show how the bubble looks. They were not captured in a real game.
