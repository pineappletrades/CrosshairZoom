#Requires AutoHotkey v2.0 64-bit
#SingleInstance Force
; ------------------------------------------------------------
; BubbleZoom - hold a key to show a zoom bubble (circle or box)
; anywhere on the screen, zooming in on any spot you choose. Uses the Windows Magnification API
; (same as Windows Magnifier). Nothing is injected into any game.
;
; Hold or toggle: your zoom key (default: mouse side button) -> show bubble
; Scroll:  Zoom in / out (while holding)
; F4:      Open settings window (also: tray icon -> Settings)
; F9/F8:   Zoom in / out
; F7/F6:   Bubble bigger / smaller
; F5:      Cycle shape (circle, box, rectangle, hexagon, star, Star of David, heart)
; F10:     Quit
; Tip: run your game in Borderless Windowed.
; ------------------------------------------------------------

CoordMode("Mouse", "Screen")

; ===== Defaults =====
global SHAPES      := ["circle", "box", "rectangle", "hexagon", "star", "david", "heart"]
global SHAPE_NAMES := ["Circle", "Box", "Rectangle", "Hexagon", "Star", "Star of David", "Heart"]
global DEF_ZOOM := 2.0, DEF_SIZE := 300, DEF_SHAPE := "circle", DEF_KEY := "XButton2"
global DEF_MODE := "hold"      ; "hold" = zoom while held, "toggle" = press once on / once off
global REFRESH  := 8            ; ms between frames (8 = ~120 fps)
global SW := A_ScreenWidth, SH := A_ScreenHeight
; ====================

; Load saved settings from BubbleZoom.ini next to this script
global INI      := A_ScriptDir "\BubbleZoom.ini"
global ZOOM     := Float(IniRead(INI, "Bubble", "Zoom", DEF_ZOOM))
global SIZE     := Integer(IniRead(INI, "Bubble", "Size", DEF_SIZE))
global SHAPE    := IniRead(INI, "Bubble", "Shape", DEF_SHAPE)
global HOLD_KEY := IniRead(INI, "Bubble", "HoldKey", DEF_KEY)
global POSX     := Integer(IniRead(INI, "Bubble", "PosX", SW // 2))   ; where the bubble appears (center X)
global POSY     := Integer(IniRead(INI, "Bubble", "PosY", SH // 2))   ; where the bubble appears (center Y)
global SRCX     := Integer(IniRead(INI, "Bubble", "SrcX", SW // 2))   ; where it zooms in from (center X)
global SRCY     := Integer(IniRead(INI, "Bubble", "SrcY", SH // 2))   ; where it zooms in from (center Y)
global MODE     := IniRead(INI, "Bubble", "Mode", DEF_MODE)

global showing := false, syncing := false, boundKey := "", keyDown := false
global sg := 0, zoomSl := 0, zoomTxt := 0, sizeSl := 0, sizeTxt := 0
global shapeDD := 0, keyTxt := 0, keyBtn := 0
global xEdit := 0, yEdit := 0, sxEdit := 0, syEdit := 0, rHold := 0, rToggle := 0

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
F5:: SetShape(SHAPES[Mod(ShapeIndex(SHAPE), SHAPES.Length) + 1])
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

    win := "ahk_id " host.Hwnd
    switch SHAPE {
        case "circle":
            WinSetRegion("0-0 W" SIZE " H" SIZE " E", win)
        case "rectangle":                   ; 2:1 wide rectangle
            WinSetRegion("0-" Round(SIZE / 4) " W" SIZE " H" Round(SIZE / 2), win)
        case "hexagon":                     ; flat-top hexagon
            q := Round(SIZE / 4), h := Round(SIZE / 2), f := SIZE
            WinSetRegion(q "-0 " (f - q) "-0 " f "-" h " " (f - q) "-" f " " q "-" f " 0-" h, win)
        case "star":                        ; 5-point star
            WinSetRegion(StarPoints(5, 0.382), win)
        case "david":                       ; 6-point Star of David
            WinSetRegion(StarPoints(6, 0.57735), win)
        case "heart":
            WinSetRegion(HeartPoints(), win)
        default:                            ; box
            WinSetRegion(, win)
    }

    m := Buffer(36, 0)                   ; 3x3 scale matrix
    NumPut("Float", ZOOM, m, 0)
    NumPut("Float", ZOOM, m, 16)
    NumPut("Float", 1.0,  m, 32)
    DllCall("Magnification\MagSetWindowTransform", "Ptr", mag, "Ptr", m)
}

; Outline of an n-point star that fits the bubble (points alternate outer/inner)
StarPoints(n, innerRatio) {
    c := SIZE / 2, ro := SIZE / 2, ri := ro * innerRatio, pts := ""
    loop 2 * n {
        a := -1.5707963 + (A_Index - 1) * 3.14159265 / n     ; start pointing up
        rad := Mod(A_Index, 2) ? ro : ri
        pts .= Round(c + rad * Cos(a)) "-" Round(c + rad * Sin(a)) " "
    }
    return Trim(pts)
}

; Outline of a heart that fits the bubble (classic heart curve, 48 points)
HeartPoints() {
    pts := ""
    loop 48 {
        t  := (A_Index - 1) * 6.2831853 / 48
        sn := Sin(t)
        x  := 16 * sn * sn * sn
        y  := 13 * Cos(t) - 5 * Cos(2 * t) - 2 * Cos(3 * t) - Cos(4 * t)
        pts .= Round(SIZE / 2 + x * SIZE / 34) "-" Round(SIZE / 2 - (y + 2.6) * SIZE / 34) " "
    }
    return Trim(pts)
}

ShapeIndex(s) {
    for i, v in SHAPES
        if (v = s)
            return i
    return 1
}

; Point the magnifier at the zoom target and redraw
Refresh() {
    cx := SRCX, cy := SRCY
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

SetSrc(x, y) {
    global SRCX, SRCY
    SRCX := Max(0, Min(SW, Integer(x)))
    SRCY := Max(0, Min(SH, Integer(y)))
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
    IniWrite(SRCX,     INI, "Bubble", "SrcX")
    IniWrite(SRCY,     INI, "Bubble", "SrcY")
    IniWrite(MODE,     INI, "Bubble", "Mode")
    SyncGui()
    if !(sg && WinActive("ahk_id " sg.Hwnd)) {
        ToolTip("Zoom " Format("{:.2f}", ZOOM) "x  |  Size " SIZE "px  |  " SHAPE_NAMES[ShapeIndex(SHAPE)])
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
    if (shapeDD.Value != ShapeIndex(SHAPE))
        shapeDD.Choose(ShapeIndex(SHAPE))
    if (xEdit.Value != String(POSX))
        xEdit.Value := POSX
    if (yEdit.Value != String(POSY))
        yEdit.Value := POSY
    if (sxEdit.Value != String(SRCX))
        sxEdit.Value := SRCX
    if (syEdit.Value != String(SRCY))
        syEdit.Value := SRCY
    keyTxt.Text := HOLD_KEY
    rHold.Value   := (MODE = "hold")
    rToggle.Value := (MODE = "toggle")
    syncing := false
}

ShowSettings() {
    global sg, zoomSl, zoomTxt, sizeSl, sizeTxt, shapeDD, keyTxt, keyBtn
    global xEdit, yEdit, sxEdit, syEdit, rHold, rToggle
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
    shapeDD := sg.Add("DropDownList", "xm w300", SHAPE_NAMES)
    shapeDD.Choose(ShapeIndex(SHAPE))
    shapeDD.OnEvent("Change", (c, *) => syncing ? 0 : SetShape(SHAPES[c.Value]))

    ; --- Where the bubble appears ---
    Heading("Bubble appears at (X / Y)", "xm y+16")
    PosRow(&xEdit, &yEdit, POSX, POSY, "pos")

    ; --- Where it zooms in from ---
    Heading("Zooms in from (X / Y)", "xm y+16")
    PosRow(&sxEdit, &syEdit, SRCX, SRCY, "src")
    bBoth := sg.Add("Button", "xm y+8 w300 h30", "Center both")
    bBoth.OnEvent("Click", CenterBoth)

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

; One row of X / Y boxes plus "Pick on screen" and "Center" buttons
PosRow(&ex, &ey, x, y, which) {
    sg.Add("Text", "xm w16", "X")
    ex := sg.Add("Edit", "x+4 w80 Number", x)
    sg.Add("UpDown", "Range0-" SW " 0x80", x)          ; 0x80 = no thousands separator
    sg.Add("Text", "x+18 w16", "Y")
    ey := sg.Add("Edit", "x+4 w80 Number", y)
    sg.Add("UpDown", "Range0-" SH " 0x80", y)
    ex.OnEvent("Change", (*) => PosChanged(which))
    ey.OnEvent("Change", (*) => PosChanged(which))
    bPick   := sg.Add("Button", "xm y+8 w145 h30", "Pick on screen")
    bCenter := sg.Add("Button", "x+10 w145 h30", "Center")
    bPick.OnEvent("Click", (*) => PickPosition(which))
    bCenter.OnEvent("Click", (*) => (which = "pos") ? SetPos(SW // 2, SH // 2) : SetSrc(SW // 2, SH // 2))
}

PosChanged(which) {
    if syncing
        return
    if (which = "pos") {
        x := xEdit.Value, y := yEdit.Value
        if (x != "" && y != "")
            SetPos(x, y)
    } else {
        x := sxEdit.Value, y := syEdit.Value
        if (x != "" && y != "")
            SetSrc(x, y)
    }
}

; Hide the window, wait for a left click anywhere, put the bubble there
PickPosition(which) {
    sg.Hide()
    msg := (which = "pos") ? "Click where the bubble should APPEAR  (Esc = cancel)" : "Click the spot to ZOOM IN ON  (Esc = cancel)"
    ToolTip(msg)
    KeyWait("LButton")
    loop {
        if GetKeyState("Escape", "P")
            break
        if GetKeyState("LButton", "P") {
            MouseGetPos(&mx, &my)
            KeyWait("LButton")
            (which = "pos") ? SetPos(mx, my) : SetSrc(mx, my)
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

CenterBoth(*) {
    global POSX, POSY, SRCX, SRCY
    POSX := SW // 2, POSY := SH // 2
    SRCX := SW // 2, SRCY := SH // 2
    Apply()
}

ResetDefaults(*) {
    global ZOOM, SIZE, SHAPE, POSX, POSY, SRCX, SRCY, MODE
    ZOOM := DEF_ZOOM, SIZE := DEF_SIZE, SHAPE := DEF_SHAPE
    POSX := SW // 2, POSY := SH // 2, SRCX := SW // 2, SRCY := SH // 2, MODE := DEF_MODE
    BindKey(DEF_KEY)
    Apply()
}
