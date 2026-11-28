#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force
; ------------------------------------------------------------
; BubbleZoom - hold a key to show a zoom bubble (circle or box)
; anywhere on the screen. Uses the Windows Magnification API
; (same as Windows Magnifier). Nothing is injected into any game.
;
; Hold or toggle: your zoom key (default: mouse side button) -> show bubble
; Scroll:  Zoom in / out (while holding)
; F4:      Open settings window (also: tray icon -> Settings)
; F9/F8:   Zoom in / out
; F7/F6:   Bubble bigger / smaller
; F5:      Switch shape (circle <-> box)
; F10:     Quit
; Tip: run your game in Borderless Windowed.
; ------------------------------------------------------------

CoordMode("Mouse", "Screen")

; ===== Defaults =====
global DEF_ZOOM := 2.0, DEF_SIZE := 300, DEF_SHAPE := "circle", DEF_KEY := "XButton2"
global DEF_MODE := "hold"      ; "hold" = zoom while held, "toggle" = press once on / once off
global DEF_SOURCE := "center"   ; "center" = always zoom the screen center, "under" = zoom what's under the bubble
global REFRESH  := 8            ; ms between frames (8 = ~120 fps)
global SW := A_ScreenWidth, SH := A_ScreenHeight
; ====================

; Load saved settings from BubbleZoom.ini next to this script
global INI      := A_ScriptDir "\BubbleZoom.ini"
global ZOOM     := Float(IniRead(INI, "Bubble", "Zoom", DEF_ZOOM))
global SIZE     := Integer(IniRead(INI, "Bubble", "Size", DEF_SIZE))
global SHAPE    := IniRead(INI, "Bubble", "Shape", DEF_SHAPE)
global HOLD_KEY := IniRead(INI, "Bubble", "HoldKey", DEF_KEY)
global POSX     := Integer(IniRead(INI, "Bubble", "PosX", SW // 2))   ; bubble center X
global POSY     := Integer(IniRead(INI, "Bubble", "PosY", SH // 2))   ; bubble center Y
global SOURCE   := IniRead(INI, "Bubble", "Source", DEF_SOURCE)
global MODE     := IniRead(INI, "Bubble", "Mode", DEF_MODE)

global showing := false, syncing := false, boundKey := "", keyDown := false
global sg := 0, zoomSl := 0, zoomTxt := 0, sizeSl := 0, sizeTxt := 0
global rCircle := 0, rBox := 0, keyTxt := 0, keyBtn := 0
global xEdit := 0, yEdit := 0, rCenter := 0, rUnder := 0, rHold := 0, rToggle := 0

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
if !BindKey(HOLD_KEY)
    BindKey(DEF_KEY)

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

; Bind the zoom key. Works with any keyboard key or mouse button.
BindKey(key) {
    global HOLD_KEY, boundKey
    if boundKey {
        try Hotkey("~*" boundKey, "Off")
        try Hotkey("~*" boundKey " Up", "Off")
    }
    try {
        Hotkey("~*" key, KeyPressed, "On")
        Hotkey("~*" key " Up", KeyReleased, "On")
    } catch {
        if boundKey {                       ; restore the old key
            Hotkey("~*" boundKey, KeyPressed, "On")
            Hotkey("~*" boundKey " Up", KeyReleased, "On")
        }
        return false
    }
    HOLD_KEY := key, boundKey := key
    return true
}

; Hold mode: show while held. Toggle mode: each press flips on/off.
KeyPressed(*) {
    global keyDown
    if keyDown                  ; ignore key auto-repeat
        return
    keyDown := true
    if (MODE = "toggle")
        showing ? ZoomOff() : ZoomOn()
    else
        ZoomOn()
}

KeyReleased(*) {
    global keyDown
    keyDown := false
    if (MODE = "hold")
        ZoomOff()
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
    host.Move(Round(POSX - SIZE / 2), Round(POSY - SIZE / 2), SIZE, SIZE)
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

; Point the magnifier at the zoom target and redraw
Refresh() {
    cx := (SOURCE = "under") ? POSX : SW / 2
    cy := (SOURCE = "under") ? POSY : SH / 2
    srcW := SIZE / ZOOM
    left := Round(cx - srcW / 2)
    top  := Round(cy - srcW / 2)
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

SetPos(x, y) {
    global POSX, POSY
    POSX := Max(0, Min(SW, Integer(x)))
    POSY := Max(0, Min(SH, Integer(y)))
    Apply()
}

SetMode(m) {
    global MODE
    MODE := m
    ZoomOff()
    Apply()
}

SetSource(s) {
    global SOURCE
    SOURCE := s
    Apply()
}

Apply() {
    Layout()
    if showing
        Refresh()
    IniWrite(ZOOM,     INI, "Bubble", "Zoom")
    IniWrite(SIZE,     INI, "Bubble", "Size")
    IniWrite(SHAPE,    INI, "Bubble", "Shape")
    IniWrite(HOLD_KEY, INI, "Bubble", "HoldKey")
    IniWrite(POSX,     INI, "Bubble", "PosX")
    IniWrite(POSY,     INI, "Bubble", "PosY")
    IniWrite(SOURCE,   INI, "Bubble", "Source")
    IniWrite(MODE,     INI, "Bubble", "Mode")
    SyncGui()
    if !(sg && WinActive("ahk_id " sg.Hwnd)) {
        ToolTip("Zoom " Format("{:.2f}", ZOOM) "x  |  Size " SIZE "px  |  " SHAPE)
        SetTimer(() => ToolTip(), -1200)
    }
}

; Update the window's controls to match the current settings
SyncGui() {
    global syncing
    if !sg
        return
    syncing := true
    if (zoomSl.Value != Round(ZOOM * 100))
        zoomSl.Value := Round(ZOOM * 100)
    if (sizeSl.Value != SIZE)
        sizeSl.Value := SIZE
    zoomTxt.Text := Format("{:.2f}", ZOOM) "x"
    sizeTxt.Text := SIZE " px"
    rCircle.Value := (SHAPE = "circle")
    rBox.Value    := (SHAPE = "box")
    rCenter.Value := (SOURCE = "center")
    rUnder.Value  := (SOURCE = "under")
    if (xEdit.Value != String(POSX))
        xEdit.Value := POSX
    if (yEdit.Value != String(POSY))
        yEdit.Value := POSY
    keyTxt.Text := HOLD_KEY
    rHold.Value   := (MODE = "hold")
    rToggle.Value := (MODE = "toggle")
    syncing := false
}

ShowSettings() {
    global sg, zoomSl, zoomTxt, sizeSl, sizeTxt, rCircle, rBox, keyTxt, keyBtn
    global xEdit, yEdit, rCenter, rUnder, rHold, rToggle
    if sg {
        sg.Show()
        return
    }
    sg := Gui("+AlwaysOnTop", "BubbleZoom Settings")
    sg.SetFont("s10", "Segoe UI")
    sg.MarginX := 18, sg.MarginY := 14

    ; --- Zoom ---
    Heading("Zoom level", "xm w200")
    zoomTxt := sg.Add("Text", "x+0 w100 Right", "")
    zoomSl  := sg.Add("Slider", "xm w300 Range125-600 Line25 Page25 NoTicks", Round(ZOOM * 100))
    zoomSl.OnEvent("Change", (c, *) => syncing ? 0 : SetZoom(c.Value / 100))

    ; --- Size ---
    Heading("Bubble size", "xm y+10 w200")
    sizeTxt := sg.Add("Text", "x+0 w100 Right", "")
    sizeSl  := sg.Add("Slider", "xm w300 Range100-1000 Line10 Page50 NoTicks", SIZE)
    sizeSl.OnEvent("Change", (c, *) => syncing ? 0 : SetSize(c.Value))

    ; --- Shape ---
    Heading("Shape", "xm y+10")
    rCircle := sg.Add("Radio", "xm Group", "Circle")
    rBox    := sg.Add("Radio", "x+30", "Box")
    rCircle.OnEvent("Click", (*) => SetShape("circle"))
    rBox.OnEvent("Click", (*) => SetShape("box"))

    ; --- Position ---
    Heading("Bubble position (center, in pixels)", "xm y+16")
    sg.Add("Text", "xm w16", "X")
    xEdit := sg.Add("Edit", "x+4 w80 Number", POSX)
    sg.Add("UpDown", "Range0-" SW " 0x80", POSX)          ; 0x80 = no thousands separator
    sg.Add("Text", "x+18 w16", "Y")
    yEdit := sg.Add("Edit", "x+4 w80 Number", POSY)
    sg.Add("UpDown", "Range0-" SH " 0x80", POSY)
    xEdit.OnEvent("Change", PosChanged)
    yEdit.OnEvent("Change", PosChanged)

    btnPick   := sg.Add("Button", "xm y+8 w145 h30", "Pick on screen")
    btnCenter := sg.Add("Button", "x+10 w145 h30", "Center")
    btnPick.OnEvent("Click", PickPosition)
    btnCenter.OnEvent("Click", (*) => SetPos(SW // 2, SH // 2))

    sg.Add("Text", "xm y+10", "Zoom into:")
    rCenter := sg.Add("Radio", "xm Group", "Screen center (crosshair)")
    rUnder  := sg.Add("Radio", "xm", "Whatever is under the bubble")
    rCenter.OnEvent("Click", (*) => SetSource("center"))
    rUnder.OnEvent("Click", (*) => SetSource("under"))

    ; --- Hotkey ---
    Heading("Zoom key", "xm y+16")
    keyTxt := sg.Add("Edit", "xm w145 ReadOnly Center", HOLD_KEY)
    keyBtn := sg.Add("Button", "x+10 w145 h26", "Change key...")
    keyBtn.OnEvent("Click", CaptureKey)
    rHold   := sg.Add("Radio", "xm y+8 Group", "Hold to zoom")
    rToggle := sg.Add("Radio", "x+30", "Toggle on / off")
    rHold.OnEvent("Click", (*) => SetMode("hold"))
    rToggle.OnEvent("Click", (*) => SetMode("toggle"))

    ; --- Bottom ---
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

Heading(text, opts) {
    sg.SetFont("s10 bold")
    sg.Add("Text", opts, text)
    sg.SetFont("s10 norm")
}

PosChanged(*) {
    if syncing
        return
    x := xEdit.Value, y := yEdit.Value
    if (x = "" || y = "")
        return
    SetPos(x, y)
}

; Hide the window, wait for a left click anywhere, put the bubble there
PickPosition(*) {
    sg.Hide()
    ToolTip("Click anywhere to place the bubble  (Esc = cancel)")
    KeyWait("LButton")
    loop {
        if GetKeyState("Escape", "P")
            break
        if GetKeyState("LButton", "P") {
            MouseGetPos(&mx, &my)
            KeyWait("LButton")
            SetPos(mx, my)
            break
        }
        Sleep(10)
    }
    ToolTip()
    sg.Show()
    ZoomOn(), SetTimer(ZoomOff, -2000)
}

; Wait for the next key or mouse button press and use it as the zoom key
CaptureKey(*) {
    keyBtn.Enabled := false
    keyTxt.Text := "Press any key..."
    KeyWait("LButton")                     ; let go of the click on the button
    Sleep(150)
    found := ""
    start := A_TickCount
    while (A_TickCount - start < 10000 && found = "") {
        loop 253 {
            vk := A_Index + 1              ; vk02..vkFE (skips left click)
            code := Format("vk{:02X}", vk)
            if GetKeyState(code, "P") {
                found := (vk = 0x1B) ? "ESC" : code
                break
            }
        }
        Sleep(10)
    }
    keyBtn.Enabled := true
    if (found = "" || found = "ESC") {
        keyTxt.Text := HOLD_KEY            ; timed out or cancelled
        return
    }
    name := GetKeyName(found)
    if (name = "")
        name := found
    KeyWait(name)                          ; don't trigger zoom right away
    if !BindKey(name) {
        MsgBox("That key can't be used. Try another one.", "BubbleZoom", "Icon!")
        keyTxt.Text := HOLD_KEY
        return
    }
    Apply()
}

ResetDefaults(*) {
    global ZOOM, SIZE, SHAPE, POSX, POSY, SOURCE, MODE
    ZOOM := DEF_ZOOM, SIZE := DEF_SIZE, SHAPE := DEF_SHAPE
    POSX := SW // 2, POSY := SH // 2, SOURCE := DEF_SOURCE, MODE := DEF_MODE
    BindKey(DEF_KEY)
    Apply()
}
