#Requires AutoHotkey v2.0 64-bit
;@Ahk2Exe-SetName CrosshairZoom
;@Ahk2Exe-SetDescription CrosshairZoom - crosshair overlay and zoom bubble
;@Ahk2Exe-SetVersion 1.0.0
global APP_VER := "dev"     ; replaced with the build number by GitHub Actions
#SingleInstance Force
#Include %A_ScriptDir%\Crosshair.ahk   ; crosshair module (must load first: it sets up its globals)
; ------------------------------------------------------------
; CrosshairZoom - a crosshair overlay plus a zoom bubble you can place
; anywhere on screen, zooming in on any spot you choose.
; Uses the Windows Magnification API and GDI+ overlays.
; Nothing is injected into any game.
;
; F2:      Crosshair key (default; change it in F3). Toggle, hold, or hold-to-hide
; F3:      Open the app on the Crosshair tab (shapes, colors, images, 10 profiles)
; Ctrl+Alt+1 ... 0:  Switch crosshair profile
;
; Hold or toggle: your zoom key (default: mouse side button) -> show bubble
; Scroll:  Zoom in / out (while holding)
; F4:      Open the app on the Zoom tab (also: tray icon)
; F9/F8:   Zoom in / out
; F7/F6:   Bubble bigger / smaller
; F5:      Cycle shape (circle, box, rectangle, hexagon, star, Star of David, heart)
; F10:     Quit
; Tip: run your game in Borderless Windowed.
; ------------------------------------------------------------

CoordMode("Mouse", "Screen")
DetectHiddenWindows(true)     ; our overlay windows start hidden; let Win* functions find them

; Automated test (only when CZ_SMOKETEST is set, e.g. on GitHub Actions):
; print runtime errors to the console instead of showing a popup.
if EnvGet("CZ_SMOKETEST") {
    OnError(SmokeError)
    SetTimer(SmokeTest, -1500)
}

; ===== Defaults =====
global SHAPES      := ["circle", "box", "rectangle", "hexagon", "star", "david", "heart"]
global SHAPE_NAMES := ["Circle", "Box", "Rectangle", "Hexagon", "Star", "Star of David", "Heart"]
global DEF_ZOOM := 2.0, DEF_SIZE := 300, DEF_SHAPE := "circle", DEF_KEY := "XButton2"
global DEF_MODE := "hold"      ; "hold" = zoom while held, "toggle" = press once on / once off
global REFRESH_MS  := 8            ; ms between frames (8 = ~120 fps)
global SW := A_ScreenWidth, SH := A_ScreenHeight
; ====================

; Load saved settings from CrosshairZoom.ini next to this script
global INI      := A_ScriptDir "\CrosshairZoom.ini"
if !FileExist(INI) && FileExist(A_ScriptDir "\BubbleZoom.ini")      ; keep settings from the old name
    FileCopy(A_ScriptDir "\BubbleZoom.ini", INI)
global ZOOM     := Float(IniRead(INI, "Bubble", "Zoom", DEF_ZOOM))
global SIZE     := Integer(IniRead(INI, "Bubble", "Size", DEF_SIZE))
global SHAPE    := IniRead(INI, "Bubble", "Shape", DEF_SHAPE)
global HOLD_KEY := IniRead(INI, "Bubble", "HoldKey", DEF_KEY)
global POSX     := Integer(IniRead(INI, "Bubble", "PosX", SW // 2))   ; where the bubble appears (center X)
global POSY     := Integer(IniRead(INI, "Bubble", "PosY", SH // 2))   ; where the bubble appears (center Y)
global SRCX     := Integer(IniRead(INI, "Bubble", "SrcX", SW // 2))   ; where it zooms in from (center X)
global SRCY     := Integer(IniRead(INI, "Bubble", "SrcY", SH // 2))   ; where it zooms in from (center Y)
global MODE     := IniRead(INI, "Bubble", "Mode", DEF_MODE)

global appTab := 0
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
global mag := DllCall("CreateWindowEx", "UInt", 0, "Str", "Magnifier", "Str", "CrosshairZoom"
    , "UInt", 0x50000000                       ; WS_CHILD | WS_VISIBLE
    , "Int", 0, "Int", 0, "Int", SIZE, "Int", SIZE
    , "Ptr", host.Hwnd, "Ptr", 0
    , "Ptr", DllCall("GetModuleHandle", "Ptr", 0, "Ptr"), "Ptr", 0, "Ptr")
if !mag {
    MsgBox("Couldn't create the magnifier window.")
    ExitApp()
}

global outlinesOn := false
global outSrc := MakeOutline("FF2020")   ; red  = zooms in from here
global outPos := MakeOutline("2080FF")   ; blue = bubble appears here

CrosshairInit()

; Don't let the bubble magnify itself, the outlines or the crosshair
hwndList := Buffer(A_PtrSize * 4)
NumPut("Ptr", host.Hwnd, "Ptr", outSrc.gui.Hwnd, "Ptr", outPos.gui.Hwnd, "Ptr", chGui.Hwnd, hwndList)
DllCall("Magnification\MagSetWindowFilterList", "Ptr", mag, "UInt", 0, "Int", 4, "Ptr", hwndList)

Layout()
if !BindKey(HOLD_KEY)
    BindKey(DEF_KEY)

; Tray menu
A_TrayMenu.Add()
A_TrayMenu.Add("Crosshair tab (F3)", (*) => ShowCrosshairSettings())
A_TrayMenu.Add("Zoom tab (F4)", (*) => ShowSettings())
A_TrayMenu.Add("Crosshair on / off", (*) => ToggleCrosshair())
A_TrayMenu.Default := "Crosshair tab (F3)"
A_IconTip := "CrosshairZoom build " APP_VER " - F3 crosshair, F4 zoom"

F3:: ShowCrosshairSettings()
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
    RaiseCrosshair()
    SetTimer(Refresh, REFRESH_MS)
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

    WinSetRegion(ShapeRegion(SIZE, 0), "ahk_id " host.Hwnd)

    m := Buffer(36, 0)                   ; 3x3 scale matrix
    NumPut("Float", ZOOM, m, 0)
    NumPut("Float", ZOOM, m, 16)
    NumPut("Float", 1.0,  m, 32)
    DllCall("Magnification\MagSetWindowTransform", "Ptr", mag, "Ptr", m)
}

; Region string for the current shape, sized sz x sz, shifted by off pixels
ShapeRegion(sz, off) {
    switch SHAPE {
        case "circle":
            return off "-" off " W" sz " H" sz " E"
        case "rectangle":                   ; 2:1 wide rectangle
            return off "-" (off + Round(sz / 4)) " W" sz " H" Round(sz / 2)
        case "hexagon":                     ; flat-top hexagon
            q := sz / 4
            return Pts([[q, 0], [sz - q, 0], [sz, sz / 2], [sz - q, sz], [q, sz], [0, sz / 2]], off)
        case "star":                        ; 5-point star
            return StarPoints(5, 0.382, sz, off)
        case "david":                       ; 6-point Star of David
            return StarPoints(6, 0.57735, sz, off)
        case "heart":
            return HeartPoints(sz, off)
        default:                            ; box
            return off "-" off " W" sz " H" sz
    }
}

Pts(list, off) {
    out := ""
    for p in list
        out .= Round(p[1] + off) "-" Round(p[2] + off) " "
    return Trim(out)
}

; n-point star (points alternate outer/inner radius), pointing up
StarPoints(n, innerRatio, sz, off) {
    c := sz / 2, ri := c * innerRatio, list := []
    loop 2 * n {
        a := -1.5707963 + (A_Index - 1) * 3.14159265 / n
        rad := Mod(A_Index, 2) ? c : ri
        list.Push([c + rad * Cos(a), c + rad * Sin(a)])
    }
    return Pts(list, off)
}

; Heart (classic heart curve, 48 points)
HeartPoints(sz, off) {
    list := []
    loop 48 {
        t  := (A_Index - 1) * 6.2831853 / 48
        sn := Sin(t)
        x  := 16 * sn * sn * sn
        y  := 13 * Cos(t) - 5 * Cos(2 * t) - 2 * Cos(3 * t) - Cos(4 * t)
        list.Push([sz / 2 + x * sz / 34, sz / 2 - (y + 2.6) * sz / 34])
    }
    return Pts(list, off)
}

; ================= Outlines (shown while the settings window is open) =================
; Red  = the area being zoomed in on (zooms from)
; Blue = where the bubble will appear

; A click-through, always-on-top colored ring in the current shape
MakeOutline(color) {
    g := Gui("+AlwaysOnTop -Caption +ToolWindow -DPIScale +E0x20")
    g.BackColor := color
    inner := g.Add("Text", "x0 y0 w10 h10 BackgroundFF00FF")   ; magenta = see-through
    g.Show("Hide w10 h10")
    WinSetTransColor("FF00FF", "ahk_id " g.Hwnd)
    return {gui: g, inner: inner}
}

DrawOutline(o, cx, cy, sz, thick := 3) {
    sz := Max(Round(sz), 2 * thick + 6)
    o.gui.Move(Round(cx - sz / 2), Round(cy - sz / 2), sz, sz)
    WinSetRegion(ShapeRegion(sz, 0), "ahk_id " o.gui.Hwnd)
    o.inner.Move(0, 0, sz, sz)
    WinSetRegion(ShapeRegion(sz - 2 * thick, thick), "ahk_id " o.inner.Hwnd)
}

UpdateOutlines() {
    if !outlinesOn
        return
    DrawOutline(outPos, POSX, POSY, SIZE)
    DrawOutline(outSrc, SRCX, SRCY, SIZE / ZOOM)
    outPos.gui.Show("NA")
    outSrc.gui.Show("NA")
}

ShowOutlines() {
    global outlinesOn
    outlinesOn := true
    UpdateOutlines()
}

HideOutlines() {
    global outlinesOn
    outlinesOn := false
    outPos.gui.Hide()
    outSrc.gui.Hide()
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
    UpdateOutlines()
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

; ================= App window: tab panel at the top (Crosshair | Zoom) =================

OpenApp(tabIndex := 1) {
    global sg, cg, appTab
    if !sg {
        sg := Gui("+AlwaysOnTop", "CrosshairZoom  (build " APP_VER ")")
        cg := sg                                   ; both tabs live in this one window
        sg.SetFont("s10", "Segoe UI")
        sg.MarginX := 14, sg.MarginY := 12
        appTab := sg.Add("Tab3", "xm ym", ["   Crosshair   ", "   Zoom   "])
        appTab.UseTab(1)
        BuildCrosshairTab()
        appTab.UseTab(2)
        BuildZoomTab()
        appTab.UseTab()
        appTab.OnEvent("Change", (*) => TabChanged())
        sg.OnEvent("Close", (*) => (HideOutlines(), sg.Hide()))
        SyncGui()
        ChSync()
    }
    appTab.Choose(tabIndex)
    TabChanged()
    sg.Show("AutoSize")
}

; Red / blue zoom outlines only show while the Zoom tab is open
TabChanged() {
    if (appTab.Value = 2)
        ShowOutlines()
    else
        HideOutlines()
}

ShowSettings(*) => OpenApp(2)
ShowCrosshairSettings(*) => OpenApp(1)

BuildZoomTab() {
    global zoomSl, zoomTxt, sizeSl, sizeTxt, shapeDD, keyTxt, keyBtn
    global xEdit, yEdit, sxEdit, syEdit, rHold, rToggle

    ; --- Zoom ---
    Heading("Zoom level", "Section w200")
    zoomTxt := sg.Add("Text", "x+0 w100 Right", "")
    zoomSl  := sg.Add("Slider", "xs w300 Range125-600 Line25 Page25 NoTicks", Round(ZOOM * 100))
    zoomSl.OnEvent("Change", (c, *) => syncing ? 0 : SetZoom(c.Value / 100))

    ; --- Size ---
    Heading("Bubble size", "xs y+10 w200")
    sizeTxt := sg.Add("Text", "x+0 w100 Right", "")
    sizeSl  := sg.Add("Slider", "xs w300 Range100-1000 Line10 Page50 NoTicks", SIZE)
    sizeSl.OnEvent("Change", (c, *) => syncing ? 0 : SetSize(c.Value))

    ; --- Shape ---
    Heading("Shape", "xs y+10")
    shapeDD := sg.Add("DropDownList", "xs w300", SHAPE_NAMES)
    shapeDD.Choose(ShapeIndex(SHAPE))
    shapeDD.OnEvent("Change", (c, *) => syncing ? 0 : SetShape(SHAPES[c.Value]))

    ; --- Where the bubble appears ---
    Heading("Bubble appears at (X / Y)", "xs y+16")
    PosRow(&xEdit, &yEdit, POSX, POSY, "pos")

    ; --- Where it zooms in from ---
    Heading("Zooms in from (X / Y)", "xs y+16")
    PosRow(&sxEdit, &syEdit, SRCX, SRCY, "src")
    bBoth := sg.Add("Button", "xs y+8 w300 h30", "Center both")
    bBoth.OnEvent("Click", CenterBoth)

    ; --- Hotkey ---
    Heading("Zoom key", "xs y+16")
    keyTxt := sg.Add("Edit", "xs w145 ReadOnly Center", HOLD_KEY)
    keyBtn := sg.Add("Button", "x+10 w145 h26", "Change key...")
    keyBtn.OnEvent("Click", CaptureKey)
    rHold   := sg.Add("Radio", "xs y+8 Group", "Hold to zoom")
    rToggle := sg.Add("Radio", "x+30", "Toggle on / off")
    rHold.OnEvent("Click", (*) => SetMode("hold"))
    rToggle.OnEvent("Click", (*) => SetMode("toggle"))

    ; --- Bottom ---
    btnPrev  := sg.Add("Button", "xs y+18 w145 h32", "Preview (3 sec)")
    btnReset := sg.Add("Button", "x+10 w145 h32", "Reset defaults")
    btnPrev.OnEvent("Click", (*) => (ZoomOn(), SetTimer(ZoomOff, -3000)))
    btnReset.OnEvent("Click", ResetDefaults)

    sg.SetFont("s9 c808080")
    sg.Add("Text", "xs y+12 w300", "Changes apply instantly and are saved automatically.")

    sg.SetFont("s10 cDefault")
}

Heading(text, opts) {
    sg.SetFont("s10 bold")
    sg.Add("Text", opts, text)
    sg.SetFont("s10 norm")
}

; One row of X / Y boxes plus "Pick on screen" and "Center" buttons
PosRow(&ex, &ey, x, y, which) {
    sg.Add("Text", "xs w16", "X")
    ex := sg.Add("Edit", "x+4 w80 Number", x)
    sg.Add("UpDown", "Range0-" SW " 0x80", x)          ; 0x80 = no thousands separator
    sg.Add("Text", "x+18 w16", "Y")
    ey := sg.Add("Edit", "x+4 w80 Number", y)
    sg.Add("UpDown", "Range0-" SH " 0x80", y)
    ex.OnEvent("Change", (*) => PosChanged(which))
    ey.OnEvent("Change", (*) => PosChanged(which))
    bPick   := sg.Add("Button", "xs y+8 w145 h30", "Pick on screen")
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
        MouseGetPos(&mx, &my)
        if (which = "pos")
            DrawOutline(outPos, mx, my, SIZE)          ; blue follows the mouse
        else
            DrawOutline(outSrc, mx, my, SIZE / ZOOM)   ; red follows the mouse
        if GetKeyState("LButton", "P") {
            KeyWait("LButton")
            (which = "pos") ? SetPos(mx, my) : SetSrc(mx, my)
            break
        }
        Sleep(10)
    }
    ToolTip()
    UpdateOutlines()                      ; snap back if cancelled
    sg.Show()
    ZoomOn(), SetTimer(ZoomOff, -2000)
}

; Wait for the next key or mouse button press. Returns its name, or "" if cancelled (Esc / 10 s).
; Keyboard: InputHook catches every key (and swallows it so nothing else reacts).
; Mouse: right / middle / side buttons are polled at the same time.
CaptureAnyKey() {
    KeyWait("LButton")                     ; let go of the click on the button
    Suspend(true)                          ; our own hotkeys (F3, zoom key...) pause while choosing
    ih := InputHook("L0 T10")
    ih.KeyOpt("{All}", "ES")               ; any key ends the wait and is swallowed
    ih.Start()
    mouse := ""
    while ih.InProgress {
        for btn in ["RButton", "MButton", "XButton1", "XButton2"]
            if GetKeyState(btn, "P") {
                mouse := btn
                ih.Stop()
                break
            }
        Sleep(10)
    }
    Suspend(false)
    global lastCapture := ih.EndReason " / " ih.EndKey
    if (mouse != "") {
        KeyWait(mouse)
        return mouse
    }
    if (ih.EndReason != "EndKey" || ih.EndKey = "Escape")
        return ""
    name := GetKeyName(ih.EndKey)
    return (name != "") ? name : ih.EndKey
}

CaptureKey(*) {
    keyBtn.Enabled := false
    keyTxt.Text := "Press a key... (Esc = cancel)"
    name := CaptureAnyKey()
    keyBtn.Enabled := true
    if (name = "") {
        keyTxt.Text := HOLD_KEY
        return
    }
    if (name = CH_KEY) {
        MsgBox(name " is already the crosshair key. Pick a different key.", "CrosshairZoom", "Icon!")
        keyTxt.Text := HOLD_KEY
        return
    }
    if !BindKey(name) {
        MsgBox("That key can't be used. Try another one.", "CrosshairZoom", "Icon!")
        keyTxt.Text := HOLD_KEY
        return
    }
    Apply()
    ToolTip("Zoom key set to " name)
    SetTimer(() => ToolTip(), -1500)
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


; ================= Automated smoke test =================
SmokeError(e, *) {
    FileAppend("RUNTIME ERROR: " e.Message " | " e.Extra " | " e.What " | line " e.Line "`n", "*")
    ExitApp(2)
}

SmokeTest() {
    FileAppend("started`n", "*")
    if !CH_ON
        ToggleCrosshair()
    for st in CH_STYLES {
        CH["Style"] := st
        CH["Dot"] := 1
        RenderCrosshair()
    }
    FileAppend("crosshair styles ok`n", "*")
    OpenApp(1)
    OpenApp(2)
    FileAppend("app window + tabs ok`n", "*")
    for sh in SHAPES
        SetShape(sh)
    SetPos(500, 300), SetSrc(800, 450)
    ZoomOn(), Sleep(300), ZoomOff()
    FileAppend("zoom shapes + bubble ok`n", "*")
    SetTimer(() => Send("q"), -400)
    k1 := CaptureAnyKey()
    SetTimer(() => Send("{Numpad5}"), -400)
    k2 := CaptureAnyKey()
    SetTimer(() => Send("{Escape}"), -400)
    k3 := CaptureAnyKey()
    FileAppend("captured: [" k1 "] [" k2 "] [" k3 "]  last=" lastCapture "`n", "*")
    ; also check whether this machine delivers simulated keys at all
    ih2 := InputHook("L1 T2"), ih2.Start(), SetTimer(() => SendEvent("z"), -300), ih2.Wait()
    FileAppend("plain InputHook test: reason=" ih2.EndReason " input=[" ih2.Input "]`n", "*")
    if (k1 != "q" || k2 != "Numpad5" || k3 != "")
        throw Error("key capture returned the wrong keys")
    if !(BindKey("q") && ChBindKey("Numpad5"))
        throw Error("could not bind captured keys")
    FileAppend("key capture + binding ok`n", "*")
    SetChKeyMode("hold"), SetChKeyMode("toggle")
    SwitchProfile(2), SwitchProfile(1)
    FileAppend("SMOKE OK`n", "*")
    ExitApp(0)
}

