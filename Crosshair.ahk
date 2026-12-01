; ------------------------------------------------------------
; Crosshair overlay module for CrosshairZoom.
; Draws a crosshair (or your own image) on a click-through,
; always-on-top window using GDI+. Nothing is injected into games.
; 10 profiles, saved in the same .ini as the zoom settings.
; ------------------------------------------------------------

global CH := Map(), CH_PROFILE := 1, CH_ON := false
global CH_KEY := "F2", CH_KEYMODE := "toggle", chBound := "", chHeld := false
global chKeyTxt := 0, chKeyBtn := 0, chModeRb := []
global CH_MODES := ["toggle", "hold", "holdhide"]
global chGui := 0, cg := 0, chSyncing := false
global chCtl := Map(), chLbl := Map(), chProf := []
global chColorSw := 0, chOutSw := 0, chStyleDD := 0, chNameEd := 0, chImgTxt := 0
global chOffX := 0, chOffY := 0, chShowCb := 0, chDotCb := 0

global CH_STYLES      := ["cross", "t", "x", "circle", "square", "triangle", "dot", "image"]
global CH_STYLE_NAMES := ["Cross", "T-shape", "X", "Circle", "Square", "Triangle", "Dot only", "Image (upload)"]
global CH_PRESETS     := ["00FF00", "FF0000", "00FFFF", "FFFF00", "FF00FF", "FFFFFF", "0080FF", "FF8000"]

ChDefaults(n) => Map(
    "Name", "Profile " n, "Style", "cross",
    "Color", "00FF00", "OutlineColor", "000000",
    "Opacity", 100, "Length", 8, "Thick", 2, "Gap", 4, "Outline", 1,
    "Dot", 0, "DotSize", 3, "Rotate", 0,
    "Image", "", "Scale", 100, "OffX", 0, "OffY", 0)

; ================= Setup =================

CrosshairInit() {
    global CH_PROFILE, CH_ON, chGui
    DllCall("LoadLibrary", "Str", "gdiplus", "Ptr")
    si := Buffer(24, 0), NumPut("UInt", 1, si)
    DllCall("gdiplus\GdiplusStartup", "UPtr*", &tok := 0, "Ptr", si, "Ptr", 0)

    CH_PROFILE := Integer(IniRead(INI, "CrosshairMain", "Profile", 1))
    CH_ON      := IniRead(INI, "CrosshairMain", "Enabled", 0) = 1
    CH_KEYMODE := IniRead(INI, "CrosshairMain", "KeyMode", "toggle")
    LoadProfile(CH_PROFILE)

    ; layered (per-pixel alpha) + click-through + always on top
    chGui := Gui("-Caption +AlwaysOnTop +ToolWindow -DPIScale +E0x80020")
    chGui.Show("Hide")
    if !ChBindKey(IniRead(INI, "CrosshairMain", "Key", "F2"))
        ChBindKey("F2")
    loop 10
        Hotkey("^!" Mod(A_Index, 10), SwitchProfile.Bind(A_Index))   ; Ctrl+Alt+1..0
    RenderCrosshair()
}

LoadProfile(n) {
    global CH
    CH := Map()
    for k, v in ChDefaults(n) {
        val := IniRead(INI, "Crosshair" n, k, v)
        CH[k] := (IsNumber(v) && !InStr(k, "Color")) ? Number(val) : val
    }
}

SaveProfile() {
    for k, v in CH
        IniWrite(v, INI, "Crosshair" CH_PROFILE, k)
}

SwitchProfile(n, *) {
    global CH_PROFILE
    CH_PROFILE := n
    IniWrite(n, INI, "CrosshairMain", "Profile")
    LoadProfile(n)
    ChSync()
    RenderCrosshair()
    if !(cg && WinActive("ahk_id " cg.Hwnd)) {
        ToolTip("Crosshair profile " n ": " CH["Name"])
        SetTimer(() => ToolTip(), -1200)
    }
}

; ----- Crosshair key: toggle / hold to show / hold to hide -----
ChBindKey(key) {
    global CH_KEY, chBound
    if chBound {
        try Hotkey("~*" chBound, "Off")
        try Hotkey("~*" chBound " Up", "Off")
    }
    try {
        Hotkey("~*" key, ChKeyDown, "On")
        Hotkey("~*" key " Up", ChKeyUp, "On")
    } catch {
        if chBound {
            Hotkey("~*" chBound, ChKeyDown, "On")
            Hotkey("~*" chBound " Up", ChKeyUp, "On")
        }
        return false
    }
    CH_KEY := key, chBound := key
    IniWrite(key, INI, "CrosshairMain", "Key")
    return true
}

ChKeyDown(*) {
    global chHeld
    if chHeld                      ; ignore key auto-repeat
        return
    chHeld := true
    if (CH_KEYMODE = "toggle")
        ToggleCrosshair()
    else
        ChApplyVisibility()
}

ChKeyUp(*) {
    global chHeld
    chHeld := false
    if (CH_KEYMODE != "toggle")
        ChApplyVisibility()
}

SetChKeyMode(m, *) {
    global CH_KEYMODE
    CH_KEYMODE := m
    IniWrite(m, INI, "CrosshairMain", "KeyMode")
    ChApplyVisibility()
    ChSync()
}

; Enabled = master switch. The key mode decides when it's actually on screen.
ChVisible() {
    if !CH_ON
        return false
    if (CH_KEYMODE = "hold")
        return chHeld
    if (CH_KEYMODE = "holdhide")
        return !chHeld
    return true
}

ChApplyVisibility() {
    if ChVisible() {
        chGui.Show("NA")
        RaiseCrosshair()
    } else
        chGui.Hide()
}

ChangeChKey(*) {
    chKeyBtn.Enabled := false
    chKeyTxt.Text := "Press a key... (Esc = cancel)"
    name := CaptureAnyKey()
    chKeyBtn.Enabled := true
    if (name = "") {
        chKeyTxt.Text := CH_KEY
        return
    }
    if (name = HOLD_KEY) {
        MsgBox(name " is already the zoom key. Pick a different key.", "CrosshairZoom", "Icon!")
    } else if !ChBindKey(name) {
        MsgBox("That key can't be used. Try another one.", "CrosshairZoom", "Icon!")
    } else {
        ToolTip("Crosshair key set to " name)
        SetTimer(() => ToolTip(), -1500)
    }
    ChSync()
}

ToggleCrosshair(*) {
    global CH_ON
    CH_ON := !CH_ON
    IniWrite(CH_ON ? 1 : 0, INI, "CrosshairMain", "Enabled")
    ChSync()
    RenderCrosshair()
}

; Keep the crosshair above the zoom bubble
RaiseCrosshair() {
    if ChVisible()
        DllCall("SetWindowPos", "Ptr", chGui.Hwnd, "Ptr", -1, "Int", 0, "Int", 0, "Int", 0, "Int", 0, "UInt", 0x13)
}

; ================= Drawing (GDI+) =================

RenderCrosshair() {
    if !CH.Has("Style")                 ; safety: settings missing -> reload the profile
        LoadProfile(CH_PROFILE)
    if !CH_ON {
        chGui.Hide()
        return
    }
    s := CH, style := s["Style"]

    ; load image (if any) to know how big the canvas must be
    img := 0, iw := 0, ih := 0
    if (style = "image" && s["Image"] != "" && FileExist(s["Image"])) {
        DllCall("gdiplus\GdipLoadImageFromFile", "WStr", s["Image"], "Ptr*", &img)
        if img {
            DllCall("gdiplus\GdipGetImageWidth", "Ptr", img, "UInt*", &iw)
            DllCall("gdiplus\GdipGetImageHeight", "Ptr", img, "UInt*", &ih)
            iw := iw * s["Scale"] / 100, ih := ih * s["Scale"] / 100
        }
    }
    reach := s["Gap"] + s["Length"] + s["Thick"] + s["Outline"] * 2 + s["DotSize"] + 4
    W := Ceil(Max(reach * 1.5, Sqrt(iw * iw + ih * ih) / 2 + 2, 16)) * 2   ; 1.5 / diagonal = room for rotation

    hdc := DllCall("CreateCompatibleDC", "Ptr", 0, "Ptr")
    bi := Buffer(40, 0)
    NumPut("UInt", 40, "Int", W, "Int", -W, "UShort", 1, "UShort", 32, bi)
    hbm := DllCall("CreateDIBSection", "Ptr", hdc, "Ptr", bi, "UInt", 0, "Ptr*", &bits := 0, "Ptr", 0, "UInt", 0, "Ptr")
    obm := DllCall("SelectObject", "Ptr", hdc, "Ptr", hbm, "Ptr")
    DllCall("gdiplus\GdipCreateFromHDC", "Ptr", hdc, "Ptr*", &g := 0)

    crisp := (s["Rotate"] = 0 && (style = "cross" || style = "t" || style = "square"))
    DllCall("gdiplus\GdipSetSmoothingMode", "Ptr", g, "Int", crisp ? 3 : 4)      ; none / antialias
    DllCall("gdiplus\GdipSetInterpolationMode", "Ptr", g, "Int", 7)              ; high quality
    DllCall("gdiplus\GdipTranslateWorldTransform", "Ptr", g, "Float", W / 2, "Float", W / 2, "Int", 0)
    DllCall("gdiplus\GdipRotateWorldTransform", "Ptr", g, "Float", s["Rotate"] + (style = "x" ? 45 : 0), "Int", 0)

    a := Round(s["Opacity"] * 2.55) << 24
    if (style = "image") {
        if img
            DllCall("gdiplus\GdipDrawImageRect", "Ptr", g, "Ptr", img, "Float", -iw / 2, "Float", -ih / 2, "Float", iw, "Float", ih)
    } else {
        if (s["Outline"] > 0)
            DrawShape(g, a | Integer("0x" s["OutlineColor"]), s["Outline"])
        DrawShape(g, a | Integer("0x" s["Color"]), 0)
    }

    ; push the bitmap to the screen, centered (+ offset)
    pt := Buffer(8), NumPut("Int", Round(A_ScreenWidth / 2 + s["OffX"] - W / 2), "Int", Round(A_ScreenHeight / 2 + s["OffY"] - W / 2), pt)
    sz := Buffer(8), NumPut("Int", W, "Int", W, sz)
    src := Buffer(8, 0)
    bl := Buffer(4), NumPut("UChar", 0, "UChar", 0, "UChar", 255, "UChar", 1, bl)   ; per-pixel alpha
    DllCall("UpdateLayeredWindow", "Ptr", chGui.Hwnd, "Ptr", 0, "Ptr", pt, "Ptr", sz, "Ptr", hdc, "Ptr", src, "UInt", 0, "Ptr", bl, "UInt", 2)

    if img
        DllCall("gdiplus\GdipDisposeImage", "Ptr", img)
    DllCall("gdiplus\GdipDeleteGraphics", "Ptr", g)
    DllCall("SelectObject", "Ptr", hdc, "Ptr", obm)
    DllCall("DeleteObject", "Ptr", hbm)
    DllCall("DeleteDC", "Ptr", hdc)
    ChApplyVisibility()
}

; Draw the crosshair shape in one color. grow > 0 = outline pass (drawn bigger, behind).
DrawShape(gfx, argb, grow) {
    ; note: AutoHotkey names are case-insensitive, so every name here is unique ignoring case
    s := CH, style := s["Style"], len := s["Length"], th := s["Thick"], gap := s["Gap"], o := grow
    rad := gap + len                              ; radius for circle / square / triangle
    DllCall("gdiplus\GdipCreateSolidFill", "UInt", argb, "Ptr*", &br := 0)
    DllCall("gdiplus\GdipCreatePen1", "UInt", argb, "Float", th + 2 * o, "Int", 2, "Ptr*", &pen := 0)

    switch style {
        case "cross", "t", "x":
            arms := [[-th / 2, gap, th, len], [gap, -th / 2, len, th], [-gap - len, -th / 2, len, th]]   ; down, right, left
            if (style != "t")
                arms.Push([-th / 2, -gap - len, th, len])                                            ; up
            if (len > 0)
                for arm in arms
                    DllCall("gdiplus\GdipFillRectangle", "Ptr", gfx, "Ptr", br
                        , "Float", arm[1] - o, "Float", arm[2] - o, "Float", arm[3] + 2 * o, "Float", arm[4] + 2 * o)
        case "circle":
            DllCall("gdiplus\GdipDrawEllipse", "Ptr", gfx, "Ptr", pen, "Float", -rad, "Float", -rad, "Float", 2 * rad, "Float", 2 * rad)
        case "square":
            DllCall("gdiplus\GdipDrawRectangle", "Ptr", gfx, "Ptr", pen, "Float", -rad, "Float", -rad, "Float", 2 * rad, "Float", 2 * rad)
        case "triangle":
            pts := Buffer(24)
            loop 3 {
                ang := -1.5707963 + (A_Index - 1) * 2.0943951
                NumPut("Float", rad * Cos(ang), "Float", rad * Sin(ang), pts, (A_Index - 1) * 8)
            }
            DllCall("gdiplus\GdipDrawPolygon", "Ptr", gfx, "Ptr", pen, "Ptr", pts, "Int", 3)
    }

    if (s["Dot"] || style = "dot") {
        dr := s["DotSize"] / 2 + o
        DllCall("gdiplus\GdipFillEllipse", "Ptr", gfx, "Ptr", br, "Float", -dr, "Float", -dr, "Float", 2 * dr, "Float", 2 * dr)
    }
    DllCall("gdiplus\GdipDeletePen", "Ptr", pen)
    DllCall("gdiplus\GdipDeleteBrush", "Ptr", br)
}

; ================= Settings window =================

BuildCrosshairTab() {
    global chModeRb, chColorSw, chOutSw, chStyleDD, chNameEd, chImgTxt, chOffX, chOffY, chShowCb, chDotCb, chKeyTxt, chKeyBtn
    ; ---------- Left column ----------
    chShowCb := cg.Add("Checkbox", "Section", "Crosshair enabled")
    chShowCb.OnEvent("Click", (*) => ToggleCrosshair())

    ChHead("Crosshair key", "xs y+12")
    chKeyTxt := cg.Add("Edit", "xs w140 ReadOnly Center", CH_KEY)
    chKeyBtn := cg.Add("Button", "x+10 w140 h26", "Change key...")
    chKeyBtn.OnEvent("Click", ChangeChKey)
    chModeRb := []
    chModeRb.Push(cg.Add("Radio", "xs y+8 Group", "Toggle"))
    chModeRb.Push(cg.Add("Radio", "x+14", "Hold to show"))
    chModeRb.Push(cg.Add("Radio", "x+14", "Hold to hide"))
    for i, rb in chModeRb
        rb.OnEvent("Click", SetChKeyMode.Bind(CH_MODES[i]))

    ChHead("Profile  (Ctrl+Alt+1 ... 0)", "xs y+14")
    loop 10 {
        pos := (A_Index = 1) ? "xs Group" : (A_Index = 6) ? "xs y+4" : "x+4"
        rb := cg.Add("Radio", pos " w54 h28 +0x1000", A_Index)       ; 0x1000 = push-button look
        rb.OnEvent("Click", SwitchProfile.Bind(A_Index))
        chProf.Push(rb)
    }
    cg.Add("Text", "xs y+10", "Name")
    chNameEd := cg.Add("Edit", "x+8 w150", "")
    chNameEd.OnEvent("Change", (c, *) => ChSet("Name", c.Value))
    btnRst := cg.Add("Button", "x+6 w76 h26", "Reset")
    btnRst.OnEvent("Click", ResetProfile)

    ChHead("Shape", "xs y+14")
    chStyleDD := cg.Add("DropDownList", "xs w290", CH_STYLE_NAMES)
    chStyleDD.OnEvent("Change", (c, *) => ChSet("Style", CH_STYLES[c.Value]))
    chDotCb := cg.Add("Checkbox", "xs y+8", "Center dot")
    chDotCb.OnEvent("Click", (c, *) => ChSet("Dot", c.Value))

    ChHead("Color", "xs y+14")
    chColorSw := cg.Add("Text", "xs w44 h26 +Border", "")
    btnC := cg.Add("Button", "x+8 w110 h26", "Pick color...")
    btnC.OnEvent("Click", (*) => ChPick("Color"))
    for i, hex in CH_PRESETS {
        sw := cg.Add("Text", ((i = 1) ? "xs y+8" : "x+6") " w30 h22 +Border Background" hex, "")
        sw.OnEvent("Click", ChSet.Bind("Color", hex))
    }

    ChHead("Outline color", "xs y+14")
    chOutSw := cg.Add("Text", "xs w44 h26 +Border", "")
    btnO := cg.Add("Button", "x+8 w110 h26", "Pick color...")
    btnO.OnEvent("Click", (*) => ChPick("OutlineColor"))

    ChHead("Custom image", "xs y+14")
    btnImg := cg.Add("Button", "xs w140 h28", "Upload image...")
    btnImg.OnEvent("Click", UploadImage)
    chImgTxt := cg.Add("Text", "x+8 w142 h28 +0x200 c808080", "")              ; 0x200 = vertically centered
    cg.SetFont("s9 c808080")
    cg.Add("Text", "xs y+4 w290", "PNG with a transparent background works best.")
    cg.SetFont("s10 cDefault")

    ; ---------- Right column ----------
    ChSlider("Length", "Length", 0, 100, "ys x+40 Section")
    ChSlider("Thickness", "Thick", 1, 20)
    ChSlider("Gap", "Gap", 0, 50)
    ChSlider("Outline", "Outline", 0, 5)
    ChSlider("Dot size", "DotSize", 1, 20)
    ChSlider("Opacity %", "Opacity", 10, 100)
    ChSlider("Rotation °", "Rotate", 0, 359)
    ChSlider("Image scale %", "Scale", 10, 400)

    ChHead("Position offset (from center)", "xs y+14")
    cg.Add("Text", "xs w16", "X")
    chOffX := cg.Add("Edit", "x+4 w80", 0)
    cg.Add("UpDown", "Range-2000-2000 0x80", 0)
    cg.Add("Text", "x+18 w16", "Y")
    chOffY := cg.Add("Edit", "x+4 w80", 0)
    cg.Add("UpDown", "Range-2000-2000 0x80", 0)
    chOffX.OnEvent("Change", (c, *) => IsInteger(c.Value) ? ChSet("OffX", Integer(c.Value)) : 0)
    chOffY.OnEvent("Change", (c, *) => IsInteger(c.Value) ? ChSet("OffY", Integer(c.Value)) : 0)
    btnCen := cg.Add("Button", "xs y+8 w290 h30", "Center crosshair")
    btnCen.OnEvent("Click", (*) => (ChSet("OffX", 0), ChSet("OffY", 0)))

    cg.SetFont("s9 c808080")
    cg.Add("Text", "xs y+12 w290", "Changes apply instantly and save to the selected profile.")

    cg.SetFont("s10 cDefault")
}

ChHead(text, opts) {
    cg.SetFont("s10 bold")
    cg.Add("Text", opts, text)
    cg.SetFont("s10 norm")
}

ChSlider(label, key, mn, mx, pos := "xs y+8") {
    cg.Add("Text", pos " w200", label)
    chLbl[key] := cg.Add("Text", "x+0 w90 Right", "")
    sl := cg.Add("Slider", "xs w290 NoTicks Range" mn "-" mx, CH[key])
    sl.OnEvent("Change", (c, *) => ChSet(key, c.Value))
    chCtl[key] := sl
}

ChSet(key, val, *) {
    if chSyncing
        return
    CH[key] := val
    SaveProfile()
    ChSync(key)
    RenderCrosshair()
}

ChPick(key) {
    hex := PickColor(CH[key])
    if (hex != "")
        ChSet(key, hex)
}

; Windows color picker dialog. Returns "RRGGBB" or "" if cancelled.
PickColor(hex) {
    static cust := Buffer(64, 0)
    cc := Buffer(72, 0)                                ; CHOOSECOLOR (64-bit)
    rgb := Integer("0x" hex)
    NumPut("UInt", 72, cc, 0)
    NumPut("Ptr", cg.Hwnd, cc, 8)
    NumPut("UInt", ((rgb & 0xFF) << 16) | (rgb & 0xFF00) | ((rgb >> 16) & 0xFF), cc, 24)
    NumPut("Ptr", cust.Ptr, cc, 32)
    NumPut("UInt", 3, cc, 40)                          ; CC_RGBINIT | CC_FULLOPEN
    if !DllCall("comdlg32\ChooseColorW", "Ptr", cc)
        return ""
    bgr := NumGet(cc, 24, "UInt")
    return Format("{:02X}{:02X}{:02X}", bgr & 0xFF, (bgr >> 8) & 0xFF, (bgr >> 16) & 0xFF)
}

UploadImage(*) {
    f := FileSelect(1, , "Choose a crosshair image", "Images (*.png; *.jpg; *.jpeg; *.gif; *.bmp; *.ico)")
    if (f = "")
        return
    DirCreate(A_ScriptDir "\crosshairs")
    SplitPath(f, &name)
    dest := A_ScriptDir "\crosshairs\" name
    if (f != dest)
        FileCopy(f, dest, 1)
    CH["Image"] := dest
    ChSet("Style", "image")
}

ResetProfile(*) {
    IniDelete(INI, "Crosshair" CH_PROFILE)
    LoadProfile(CH_PROFILE)
    SaveProfile()
    ChSync()
    RenderCrosshair()
}

; Update the crosshair window's controls to match the current profile
ChSync(changed := "") {
    global chSyncing
    if !cg
        return
    chSyncing := true
    chShowCb.Value := CH_ON
    chKeyTxt.Text := CH_KEY
    for i, rb in chModeRb
        rb.Value := (CH_MODES[i] = CH_KEYMODE)
    for i, rb in chProf
        rb.Value := (i = CH_PROFILE)
    if (changed != "Name")
        chNameEd.Value := CH["Name"]
    for i, st in CH_STYLES
        if (st = CH["Style"])
            chStyleDD.Choose(i)
    chDotCb.Value := CH["Dot"]
    chColorSw.Opt("+Background" CH["Color"]), chColorSw.Redraw()
    chOutSw.Opt("+Background" CH["OutlineColor"]), chOutSw.Redraw()
    for key, sl in chCtl {
        if (sl.Value != CH[key])
            sl.Value := CH[key]
        chLbl[key].Text := CH[key]
    }
    if (CH["Image"] != "")
        SplitPath(CH["Image"], &nm), chImgTxt.Text := nm
    else
        chImgTxt.Text := "(none)"
    if (changed != "OffX")
        chOffX.Value := CH["OffX"]
    if (changed != "OffY")
        chOffY.Value := CH["OffY"]
    chSyncing := false
}
