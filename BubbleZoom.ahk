#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force
; ------------------------------------------------------------
; BubbleZoom - hold a key to show a zoom bubble (circle or box)
; in the center of the screen. Uses the Windows Magnification API
; (same as Windows Magnifier). Nothing is injected into any game.
;
; Hold:   Mouse side button (XButton2) -> show zoom bubble
; Scroll:  Zoom in / out (while holding)
; F9/F8:  Zoom in / out
; F7/F6:  Bubble bigger / smaller
; F5:     Switch shape (circle <-> box)
; F10:    Quit
; Tip: run your game in Borderless Windowed.
; ------------------------------------------------------------

; ===== Settings you can change =====
global ZOOM     := 2.0          ; zoom level (1.25 - 6.0)
global SIZE     := 300          ; bubble size in pixels (100 - 1000)
global SHAPE    := "circle"     ; "circle" or "box"
global HOLD_KEY := "XButton2"   ; e.g. "RButton", "CapsLock", "v"
global REFRESH  := 8            ; ms between frames (8 = ~120 fps)
; ===================================

global showing := false

; Load saved settings (if any) from BubbleZoom.ini next to this script
global INI := A_ScriptDir "\BubbleZoom.ini"
ZOOM  := Float(IniRead(INI, "Bubble", "Zoom",  ZOOM))
SIZE  := Integer(IniRead(INI, "Bubble", "Size",  SIZE))
SHAPE := IniRead(INI, "Bubble", "Shape", SHAPE)

DllCall("LoadLibrary", "Str", "Magnification.dll", "Ptr")
if !DllCall("Magnification\MagInitialize") {
    MsgBox("Couldn't start the Windows Magnification API.")
    ExitApp()
}
OnExit((*) => DllCall("Magnification\MagUninitialize"))

; Click-through, always-on-top, borderless host window
; (E0x80020 = WS_EX_LAYERED | WS_EX_TRANSPARENT)
global host := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x80020")
host.BackColor := "000000"
host.Show("Hide w" SIZE " h" SIZE)
WinSetTransparent(255, "ahk_id " host.Hwnd)

; The magnifier control lives inside the host window
global mag := DllCall("CreateWindowEx", "UInt", 0, "Str", "Magnifier", "Str", "BubbleZoom"
    , "UInt", 0x50000000                       ; WS_CHILD | WS_VISIBLE
    , "Int", 0, "Int", 0, "Int", SIZE, "Int", SIZE
    , "Ptr", host.Hwnd, "Ptr", 0
    , "Ptr", DllCall("GetModuleHandle", "Ptr", 0, "Ptr"), "Ptr", 0, "Ptr")
if !mag {
    MsgBox("Couldn't create the magnifier window.")
    ExitApp()
}

; Don't let the bubble magnify itself
hwndList := Buffer(A_PtrSize)
NumPut("Ptr", host.Hwnd, hwndList)
DllCall("Magnification\MagSetWindowFilterList", "Ptr", mag, "UInt", 0, "Int", 1, "Ptr", hwndList)

Layout()

Hotkey("~*" HOLD_KEY, ZoomOn)
Hotkey("~*" HOLD_KEY " Up", ZoomOff)

F9:: Change("zoom", 0.25)
F8:: Change("zoom", -0.25)
F7:: Change("size", 50)
F6:: Change("size", -50)
F5:: Change("shape", 0)
F10:: ExitApp()

; Scroll wheel changes zoom ONLY while the bubble is showing
; (normal scrolling / weapon switching works the rest of the time)
#HotIf showing
WheelUp:: Change("zoom", 0.25)
WheelDown:: Change("zoom", -0.25)
#HotIf

ZoomOn(*) {
    global showing
    if showing
        return
    showing := true
    Refresh()
    host.Show("NA")
    SetTimer(Refresh, REFRESH)
}

ZoomOff(*) {
    global showing
    showing := false
    SetTimer(Refresh, 0)
    host.Hide()
}

; Position the bubble, set its shape and zoom level
Layout() {
    x := Round(A_ScreenWidth / 2 - SIZE / 2)
    y := Round(A_ScreenHeight / 2 - SIZE / 2)
    host.Move(x, y, SIZE, SIZE)
    DllCall("SetWindowPos", "Ptr", mag, "Ptr", 0, "Int", 0, "Int", 0
        , "Int", SIZE, "Int", SIZE, "UInt", 0x14)   ; NOZORDER | NOACTIVATE

    if (SHAPE = "circle")
        WinSetRegion("0-0 W" SIZE " H" SIZE " E", "ahk_id " host.Hwnd)
    else
        WinSetRegion(, "ahk_id " host.Hwnd)

    m := Buffer(36, 0)                   ; 3x3 scale matrix
    NumPut("Float", ZOOM, m, 0)
    NumPut("Float", ZOOM, m, 16)
    NumPut("Float", 1.0,  m, 32)
    DllCall("Magnification\MagSetWindowTransform", "Ptr", mag, "Ptr", m)
}

; Point the magnifier at the center of the screen and redraw
Refresh() {
    srcW := SIZE / ZOOM
    left := Round(A_ScreenWidth / 2 - srcW / 2)
    top  := Round(A_ScreenHeight / 2 - srcW / 2)
    r := Buffer(16)
    NumPut("Int", left, "Int", top, "Int", left + Round(srcW), "Int", top + Round(srcW), r)
    DllCall("Magnification\MagSetWindowSource", "Ptr", mag, "Ptr", r)
    DllCall("InvalidateRect", "Ptr", mag, "Ptr", 0, "Int", 1)
}

Change(what, step) {
    global ZOOM, SIZE, SHAPE
    if (what = "zoom")
        ZOOM := Max(1.25, Min(6.0, ZOOM + step))
    else if (what = "size")
        SIZE := Max(100, Min(1000, SIZE + step))
    else
        SHAPE := (SHAPE = "circle") ? "box" : "circle"
    Layout()
    if showing
        Refresh()
    IniWrite(ZOOM,  INI, "Bubble", "Zoom")
    IniWrite(SIZE,  INI, "Bubble", "Size")
    IniWrite(SHAPE, INI, "Bubble", "Shape")
    ToolTip("Zoom " Format("{:.2f}", ZOOM) "x  |  Size " SIZE "px  |  " SHAPE)
    SetTimer(() => ToolTip(), -1200)
}
