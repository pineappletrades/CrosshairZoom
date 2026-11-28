#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force
; ------------------------------------------------------------
; CenterZoom - hold a key to zoom into the center of the screen.
; Uses the Windows Magnification API (same as Windows Magnifier).
; Nothing is injected into any game.
;
; Hold:      Mouse side button (XButton2)  -> zoom in
; F9 / F8:   Increase / decrease zoom level
; F10:       Quit
; Tip: set your game to Borderless Windowed. Exclusive fullscreen
;      usually ignores the magnifier.
; ------------------------------------------------------------

global ZOOM     := 2.0          ; starting zoom level (1.5 - 4.0 works well)
global HOLD_KEY := "XButton2"   ; change to "RButton", "CapsLock", "v", etc.
global zoomed   := false

DllCall("LoadLibrary", "Str", "Magnification.dll", "Ptr")
if !DllCall("Magnification\MagInitialize") {
    MsgBox("Couldn't start the Windows Magnification API.")
    ExitApp()
}
OnExit(Cleanup)

Hotkey("~*" HOLD_KEY, ZoomOn)
Hotkey("~*" HOLD_KEY " Up", ZoomOff)

F9:: ChangeZoom(0.25)
F8:: ChangeZoom(-0.25)
F10:: ExitApp()

ZoomOn(*) {
    global zoomed
    zoomed := true
    Apply(ZOOM)
}

ZoomOff(*) {
    global zoomed
    zoomed := false
    Apply(1.0)
}

ChangeZoom(step) {
    global ZOOM
    ZOOM := Max(1.25, Min(6.0, ZOOM + step))
    ToolTip("Zoom: " Format("{:.2f}", ZOOM) "x")
    SetTimer(() => ToolTip(), -800)
    if zoomed
        Apply(ZOOM)
}

Apply(level) {
    w := A_ScreenWidth, h := A_ScreenHeight
    ; offset so the exact center of the screen stays in the center
    x := Round(w / 2 - w / (2 * level))
    y := Round(h / 2 - h / (2 * level))
    DllCall("Magnification\MagSetFullscreenTransform", "Float", level, "Int", x, "Int", y)
}

Cleanup(*) {
    DllCall("Magnification\MagSetFullscreenTransform", "Float", 1.0, "Int", 0, "Int", 0)
    DllCall("Magnification\MagUninitialize")
}
