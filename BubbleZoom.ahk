#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force
; ------------------------------------------------------------
; BubbleZoom - hold a key to show a zoom bubble (circle or box)
; in the center of the screen. Uses the Windows Magnification API
; (same as Windows Magnifier). Nothing is injected into any game.
;
; Hold:    Mouse side button (XButton2) -> show zoom bubble
; Scroll:  Zoom in / out (while holding)
; F4:      Open settings window (also: tray icon -> Settings)
; F9/F8:   Zoom in / out
; F7/F6:   Bubble bigger / smaller
; F5:      Switch shape (circle <-> box)
; F10:     Quit
; Tip: run your game in Borderless Windowed.
; ------------------------------------------------------------

; ===== Defaults =====
global DEF_ZOOM := 2.0, DEF_SIZE := 300, DEF_SHAPE := "circle", DEF_KEY := "XButton2"
global REFRESH  := 8            ; ms between frames (8 = ~120 fps)
global KEYS     := ["XButton2", "XButton1", "RButton", "MButton", "CapsLock", "LAlt", "LShift", "v", "c", "z"]
; ====================

; Load saved settings from BubbleZoom.ini next to this script
global INI      := A_ScriptDir "\BubbleZoom.ini"
global ZOOM     := Float(IniRead(INI, "Bubble", "Zoom", DEF_ZOOM))
global SIZE     := Integer(IniRead(INI, "Bubble", "Size", DEF_SIZE))
global SHAPE    := IniRead(INI, "Bubble", "Shape", DEF_SHAPE)
global HOLD_KEY := IniRead(INI, "Bubble", "HoldKey", DEF_KEY)

global showing := false
global sg := 0, zoomSl := 0, zoomTxt := 0, sizeSl := 0, sizeTxt := 0
global rCircle := 0, rBox := 0, keyDD := 0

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
BindKey(HOLD_KEY)

; Tray menu
A_TrayMenu.Add()
A_TrayMenu.Add("Settings (F4)", (*) => ShowSettings())
A_TrayMenu.Default := "Settings (F4)"
A_IconTip := "BubbleZoom - F4 for settings"

F4:: ShowSettings()
F9:: SetZoom(ZOOM + 0.25)
F8:: SetZoom(ZOOM - 0.25)
F7:: SetSize(SIZE + 50)
F6:: SetSize(SIZE - 50)
F5:: SetShape(SHAPE = "circle" ? "box" : "circle")
F10:: ExitApp()

; Scroll wheel changes zoom ONLY while the bubble is showing
#HotIf showing
WheelUp:: SetZoom(ZOOM + 0.25)
WheelDown:: SetZoom(ZOOM - 0.25)
#HotIf

; ================= Bubble =================

BindKey(key) {
    global HOLD_KEY
    try {
        Hotkey("~*" HOLD_KEY, "Off")
        Hotkey("~*" HOLD_KEY " Up", "Off")
    }
    HOLD_KEY := key
    Hotkey("~*" key, ZoomOn, "On")
    Hotkey("~*" key " Up", ZoomOff, "On")
}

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

; ================= Settings =================

SetZoom(v) {
    global ZOOM
    ZOOM := Round(Max(1.25, Min(6.0, v)) * 4) / 4      ; snap to 0.25 steps
    Apply()
}

SetSize(v) {
    global SIZE
    SIZE := Round(Max(100, Min(1000, v)) / 10) * 10
    Apply()
}

SetShape(s) {
    global SHAPE
    SHAPE := s
    Apply()
}

Apply(fromGui := false) {
    Layout()
    if showing
        Refresh()
    IniWrite(ZOOM,     INI, "Bubble", "Zoom")
    IniWrite(SIZE,     INI, "Bubble", "Size")
    IniWrite(SHAPE,    INI, "Bubble", "Shape")
    IniWrite(HOLD_KEY, INI, "Bubble", "HoldKey")
    SyncGui(fromGui)
    if !(sg && WinActive("ahk_id " sg.Hwnd)) {
        ToolTip("Zoom " Format("{:.2f}", ZOOM) "x  |  Size " SIZE "px  |  " SHAPE)
        SetTimer(() => ToolTip(), -1200)
    }
}

SyncGui(fromGui := false) {
    if !sg
        return
    if !fromGui {
        zoomSl.Value := Round(ZOOM * 100)
        sizeSl.Value := SIZE
    }
    zoomTxt.Text := Format("{:.2f}", ZOOM) "x"
    sizeTxt.Text := SIZE " px"
    rCircle.Value := (SHAPE = "circle")
    rBox.Value    := (SHAPE = "box")
}

ShowSettings() {
    global sg, zoomSl, zoomTxt, sizeSl, sizeTxt, rCircle, rBox, keyDD
    if sg {
        sg.Show()
        return
    }
    sg := Gui("+AlwaysOnTop", "BubbleZoom Settings")
    sg.SetFont("s10", "Segoe UI")
    sg.MarginX := 18, sg.MarginY := 14

    sg.SetFont("s10 bold")
    sg.Add("Text", "xm w200", "Zoom level")
    sg.SetFont("s10 norm")
    zoomTxt := sg.Add("Text", "x+0 w100 Right", "")
    zoomSl  := sg.Add("Slider", "xm w300 Range125-600 TickInterval25 Line25 Page25 NoTicks", Round(ZOOM * 100))
    zoomSl.OnEvent("Change", (c, *) => (SetZoomFromGui(c.Value / 100)))

    sg.SetFont("s10 bold")
    sg.Add("Text", "xm y+12 w200", "Bubble size")
    sg.SetFont("s10 norm")
    sizeTxt := sg.Add("Text", "x+0 w100 Right", "")
    sizeSl  := sg.Add("Slider", "xm w300 Range100-1000 Line10 Page50 NoTicks", SIZE)
    sizeSl.OnEvent("Change", (c, *) => (SetSizeFromGui(c.Value)))

    sg.SetFont("s10 bold")
    sg.Add("Text", "xm y+12", "Shape")
    sg.SetFont("s10 norm")
    rCircle := sg.Add("Radio", "xm Group", "Circle")
    rBox    := sg.Add("Radio", "x+30", "Box")
    rCircle.OnEvent("Click", (*) => SetShape("circle"))
    rBox.OnEvent("Click", (*) => SetShape("box"))

    sg.SetFont("s10 bold")
    sg.Add("Text", "xm y+16", "Hold key")
    sg.SetFont("s10 norm")
    keyDD := sg.Add("DropDownList", "xm w300", KEYS)
    idx := 1
    for i, k in KEYS
        if (k = HOLD_KEY)
            idx := i
    keyDD.Choose(idx)
    keyDD.OnEvent("Change", (c, *) => (BindKey(c.Text), Apply()))

    btnPrev  := sg.Add("Button", "xm y+18 w145 h32", "Preview (3 sec)")
    btnReset := sg.Add("Button", "x+10 w145 h32", "Reset defaults")
    btnPrev.OnEvent("Click", (*) => (ZoomOn(), SetTimer(ZoomOff, -3000)))
    btnReset.OnEvent("Click", ResetDefaults)

    sg.SetFont("s9 c808080")
    sg.Add("Text", "xm y+12 w300", "Changes apply instantly and are saved automatically.")

    sg.OnEvent("Close", (*) => sg.Hide())
    SyncGui()
    sg.Show("AutoSize")
}

SetZoomFromGui(v) {
    global ZOOM
    ZOOM := Round(v * 4) / 4
    Apply(true)
}

SetSizeFromGui(v) {
    global SIZE
    SIZE := Round(v / 10) * 10
    Apply(true)
}

ResetDefaults(*) {
    global ZOOM, SIZE, SHAPE
    ZOOM := DEF_ZOOM, SIZE := DEF_SIZE, SHAPE := DEF_SHAPE
    BindKey(DEF_KEY)
    keyDD.Choose(1)
    Apply()
}
