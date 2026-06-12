#Requires AutoHotkey v2.0
#SingleInstance Force
#NoTrayIcon

DllCall("User32\SetProcessDpiAwarenessContext", "ptr", -4, "ptr") ; PER_MONITOR_AWARE_V2

; =====================================================================
; SMALL UTILS
; =====================================================================

PlayNotify(path) {
    if (!FileExist(path))
        return
    try SoundPlay(path)
}

ShowOSD(text, ms := 800) {
    static ClearTT := (*) => ToolTip()
    ToolTip(text)
    SetTimer(ClearTT, -ms)
}

; =====================================================================
; CONFIG
; =====================================================================

; ---- ControlMyMonitor (DDC/CI hardware brightness) ----
global CMM_EXE := "C:\Apps\System Tools\controlmymonitor\ControlMyMonitor.exe"
global DDC_VCP_BRIGHTNESS := 10

global _DimReconcilePending := false

; Token 3: BNQ78CE
global DIM_UP := { hotkey: "^!PgUp"
                , token: "BNQ78CE"
                , overlayDevice: "\\.\DISPLAY3"       ; initial fallback
                , useWorkArea: false
                , insetPx: 0
                , _gui: 0
                , _state: 0
                , ddcTarget: "\\.\DISPLAY3\Monitor0"  ; initial fallback
                , ddcLevels:    [100, 0, 0, 0]
                , overlayAlpha: [ 0, 0, 180, 255] }

; Token 2: SAM72C1
global DIM_DOWN := { hotkey: "^!PgDn"
                  , token: "SAM72C1"
                  , overlayDevice: "\\.\DISPLAY2"       ; initial fallback
                  , useWorkArea: false
                  , insetPx: 0
                  , _gui: 0
                  , _state: 0
                  , ddcTarget: "\\.\DISPLAY2\Monitor0"  ; initial fallback
                  , ddcLevels:    [100, 50, 0, 0]
                  , overlayAlpha: [ 0,  0, 0, 255] }

global SCENE_STATE_HOTKEY := "^!#f"   ; Ctrl+Alt+Win+F
global _SceneThirdState := false
global _CMM_OK := FileExist(CMM_EXE)

; ---- Playback device toggle ----
global AUDIO_SWITCH_HOTKEY := "^!#a"
global DEVICE_SPEAKERS_NEEDLE := "Speakers"
global DEVICE_SPEAKERS_HINT   := "Realtek USB2.0 Audio"
global DEVICE_HEADPHONES_NEEDLE := "Headphones"
global DEVICE_HEADPHONES_HINT   := "FiiO Q Series"
global AUDIO_SWITCH_TOOLTIP_MS := 900

; ---- Target mic mute ----
global MIC_MUTE_HOTKEY := "#+m"
global TARGET_MIC_NAME := "Fifine (2- USB PnP Audio Device)"
global MIC_MUTE_TOOLTIP_MS := 800
global MIC_SOUND_UNMUTE := "C:\Apps\System Tools\Scripts\src\CTON Likeable.wav"
global MIC_SOUND_MUTE   := "C:\Apps\System Tools\Scripts\src\CTON Woodblock.wav"

; ---- Mic Mute Warning (1% Workaround) ----
global MIC_WARN_ENABLE := true
global MIC_WARN_POLL_MS := 100          ; Check volume every 100ms
global MIC_WARN_THRESHOLD := 0.004       ; ~0.4% peak volume triggers the warning
global MIC_WARN_COOLDOWN_MS := 12000
global MIC_WARN_GRACE_MULT := 0.5        ; Wait (mult × cooldown) before first warn after a mute event
global MIC_SOUND_WARN := "C:\Apps\System Tools\Scripts\src\CTON Inharmonics.wav"
global _MicWarnLastTick := 0
global _MicVol := 0
global _MicMeter := 0
global _MicSavedVolume := 0.92

; ---- Voicemixer ----
global VOICEMIX_TARGET_PROCS := Map("discord.exe", true, "steam.exe", true, "steamwebhelper.exe", true, "element.exe", true)
global VOICEMIX_STEPS := [100, 70, 45, 30, 20, 15, 10, 8, 5, 2, 1, 0]
global VOICEMIX_TOOLTIP_MS := 800
global VOICEMIX_HOTKEY_DOWN := "#^!SC00C"
global VOICEMIX_HOTKEY_UP   := "#^!SC00D"
global VOICEMIX_HOTKEY_DOWN_ALT := "#^!NumpadSub"
global VOICEMIX_HOTKEY_UP_ALT   := "#^!NumpadAdd"

; ---- Screensaver ----
global SCREENSAVER_IDLE_MS := 8 * 60 * 1000   ; 8 min
global SS_MANUAL_HOTKEY := "^!Space"           ; Ctrl+Alt+Space
global SS_GRACE_MS := 3000                     ; 3s grace after manual trigger
global SS_MIC_MUTE := true                     ; Mute mic when screensaver activates
global SS_VOL_REDUCE := true                   ; Lower system volume when screensaver activates
global SS_VOL_REDUCE_PCT := 25                 ; Target volume percentage during screensaver
global _SS_GraceUntil := 0
global _SS_ManuallyTriggered := false          ; When true, only mouse movement wakes SS (not system idle)
global _SS_MicWasLive := false                 ; Was mic live before screensaver?
global _SS_SavedVolume := -1                   ; Saved system volume (-1 = not saved)
global _SS_Active := false
global _SS_PrevState_UP := 0
global _SS_PrevState_DOWN := 0

global _SS_LastMouseMoveTick := A_TickCount
global _SS_LastMouseX := 0
global _SS_LastMouseY := 0

global SCREENSAVER_MOUSE_FALLBACK := true
global _SS_AW_Gui := 0
global SCREENSAVER_AW_ALPHA := 255
global SS_POLL_COARSE_MS := 30000
global SS_POLL_FAST_MS   := 2000
global SS_FAST_WINDOW_MS := 15000
global _SS_TimerMode := "coarse"
global SS_ACTIVE_POLL_MS := 250
global SS_PREDIM_MS := 30000          ; 30s before blackout
global _SS_PreDim := false
global _SS_Applying := false
global SS_PREDIM_POLL_MS := 200

; ---- Media inhibit ----
global SS_MEDIA_INHIBIT := true
global SS_MEDIA_FLOOR_OFFSET_MS := 5 * 60 * 1000  ; When media stops, pretend idle started 5 min ago
global SS_MEDIA_PROCS := Map(
    "vivaldi.exe", true,
    "firefox.exe", true,
    "mpc-be64.exe", true,
    "mpc-be.exe", true,
    "chrome.exe", true,
    "msedge.exe", true
)
global SS_MEDIA_HOLD_MS := 20000
global _SS_MediaHoldUntil := 0
global _SS_MediaWasInhibiting := false         ; Was media blocking the screensaver?
global _SS_IdleFloor := 0                      ; Effective idle start (resets when media stops)
global SS_MEDIA_NAME_NEEDLES := ["vivaldi", "firefox", "mpc-be"]
global _SS_LastGamepadTick := A_TickCount

; ---- AW3423DW overlay toggle ----
global AW_OVERLAY_HOTKEY := "^!m"   ; Ctrl+Alt+M
global AW_OVERLAY_DEVICE := "\\.\DISPLAY1"
global AW_OVERLAY_ALPHA := 200
global AW_OVERLAY_USEWORKAREA := false
global AW_OVERLAY_INSET := 0
global _AW_OverlayGui := 0

; ---- Home Assistant ----
global HA_URL := "http://nodi1:8123"
global HA_TOKEN := "Bearer eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiI2ZGE0ZDgwZTU2OTA0NzE1YmRkMzc2NWZiMmFiYTljNCIsImlhdCI6MTc3NDYwNjkyMywiZXhwIjoyMDg5OTY2OTIzfQ.IUAVNaU7Cp0oEYn0ChveXArQy11xGXXsXO6L2SS8070"

; =====================================================================
; OLED SLEEPER (TOKEN-BASED, OVERLAY-ONLY)
; =====================================================================

global OLED_ENABLE := true
global OLED_START_BLACKED := true              ; Start with OLED blacked out on launch
global OLED_TOKEN := "DELA1E4"          ; Token 1: DELA1E4
global OLED_NEAR_WINDOW_MS := 0
global OLED_CLICKTHROUGH := true
global OLED_BLACKOUT_ALPHA := 255

; ---- Taskbar shyness defeat (StartAllBack) ----
; Places a 1px window at the top of the OLED monitor (behind the taskbar)
; so dynamic shyness thinks a window is always present, keeping the bar hidden.
global OLED_TASKBAR_SHYNESS := true
global _OLED_ShynessGui := 0

; Listen for Explorer's "TaskbarCreated" broadcast. It fires when the shell
; (and shell extensions like StartAllBack) are fully initialized — and also
; on every Explorer restart. Use it as the trigger to re-create our dummy
; window so SAB definitely sees and tracks it. Solves the boot race where
; OLED_Init runs before SAB's window hook is live.
global _SHELL_TASKBAR_CREATED_MSG := DllCall("user32\RegisterWindowMessageW", "wstr", "TaskbarCreated", "uint")
OnMessage(_SHELL_TASKBAR_CREATED_MSG, _OLED_OnTaskbarCreated)

; DPMS watcher (refresh OLED mapping after display wakes)
global _OLED_PowerNotify := 0
global GUID_CONSOLE_DISPLAY_STATE := "{6FE69556-704A-47A0-8F24-C28D936FDA47}"
global _OLED_ConsoleGuidBuf := 0
global _OLED_TimerPeriod := 0

; Watchdog — periodically re-checks display presence so the script
; self-heals after a power-cord replug or missed WM_DISPLAYCHANGE
global OLED_WATCHDOG_MS := 2000

; ---- OLED staged sleeper ----
global OLED_DIM_MS          := 5000
global OLED_DIM_ALPHA       := 220
global OLED_BLACK_DELAY_MS  := 20000
global OLED_POLL_IDLE_MS    := 2500
global OLED_POLL_ACTIVE_MS  := 600       ; dim stage — needs responsiveness for dim→black
global OLED_POLL_BLACK_MS   := 2000      ; full black — just watching for mouse wake

global _OLED := Map(
    "Disp", "",
    "Rect", 0,
    "Gui",  0,
    "On",   false,
    "Stage", 0,            ; 0=off 1=dim 2=black
    "LastActive", A_TickCount,
    "TopoPending", false,
    "RefreshPending", false
)

; =====================================================================
; MOUSE IDLE TRACKING (position polling, replaces low-level hook)
; =====================================================================
; A WH_MOUSE_LL hook fires for every mouse event system-wide, causing
; measurable CPU load during mouse movement. Polling cursor position
; from the existing timer ticks is effectively free by comparison.

; =====================================================================
; HOTKEYS
; =====================================================================

Hotkey("*" DIM_UP.hotkey,   (*) => Dim_DDC_Cycle(DIM_UP))
Hotkey("*" DIM_DOWN.hotkey, (*) => Dim_DDC_Cycle(DIM_DOWN))

Hotkey("*" AUDIO_SWITCH_HOTKEY, (*) => TogglePlaybackDevice())
Hotkey("*" MIC_MUTE_HOTKEY, (*) => ToggleTargetMicMute())

Hotkey("*" VOICEMIX_HOTKEY_DOWN,     (*) => Voicemix_StepApply("down"))
Hotkey("*" VOICEMIX_HOTKEY_UP,       (*) => Voicemix_StepApply("up"))
Hotkey("*" VOICEMIX_HOTKEY_DOWN_ALT, (*) => Voicemix_StepApply("down"))
Hotkey("*" VOICEMIX_HOTKEY_UP_ALT,   (*) => Voicemix_StepApply("up"))

Hotkey("*" SCENE_STATE_HOTKEY, (*) => Scene_ToggleThirdState())
Hotkey("*" AW_OVERLAY_HOTKEY, (*) => AW_OverlayToggle())

Hotkey("~*Esc", Screensaver_EscHandler)
Hotkey("*" SS_MANUAL_HOTKEY, (*) => Screensaver_ManualTrigger())

Hotkey("*#^!u", (*) => CallHA("light.goon_cave", "light", "toggle"))
Hotkey("*#^!ı", (*) => CallHA("switch.server_light", "switch", "toggle"))
Hotkey("*#^!o", (*) => CallHA("light.hall_light", "light", "toggle"))
Hotkey("*#^!p", (*) => CallHA("button.front_entrance_open_door", "button", "press", true))

; =====================================================================
; START TIMERS / INIT
; =====================================================================

SetTimer(Screensaver_Tick, SS_POLL_COARSE_MS)

CoordMode("Mouse", "Screen")

; Cache monitor rectangles and refresh on display changes
global _MonRectCache := Map()
OnMessage(0x007E, (*) => Global_OnDisplayChange()) ; WM_DISPLAYCHANGE

; Initial reconcile explicitly sets the tokens to displays right at start
Global_OnDisplayChange()
SetTimer(Dim_ReconcileDebounced, -500)

if (OLED_ENABLE) {
    OLED_Init()
}

; --- Check initial mic state for 0.1% warning timer ---
if (MIC_WARN_ENABLE) {
    epVol := GetCaptureEndpointVolumeByName(TARGET_MIC_NAME)
    if (epVol) {
        vol := 0.0
        try ComCall(9, epVol, "float*", &vol) ; IAudioEndpointVolume::GetMasterVolumeLevelScalar
        if (vol < 0.00005) ; Anything under 0.005% is considered muted
            MicWarn_Start()
    }
}

OnExit(App_Cleanup)

; =====================================================================
; GLOBAL DISPLAY CHANGE ROUTER
; =====================================================================

Global_OnDisplayChange() {
    global _MonRectCache, DIM_UP, DIM_DOWN
    _MonRectCache.Clear()

    ; Map hardware tokens to dynamic \\.\DISPLAY# strings
    if (disp := FindDisplayByMonitorToken(DIM_UP.token)) {
        DIM_UP.overlayDevice := disp
        DIM_UP.ddcTarget := disp "\Monitor0"
    }
    if (disp := FindDisplayByMonitorToken(DIM_DOWN.token)) {
        DIM_DOWN.overlayDevice := disp
        DIM_DOWN.ddcTarget := disp "\Monitor0"
    }

    Dim_ReconcileDebounced()
    OLED_TopoChanged()

    ; FIX #13: Reposition the AW overlay if it is visible after a display change
    AW_OverlayReposition()
}

; =====================================================================
; DIM (DDC brightness + optional overlay)
; =====================================================================

Dim_ReconcileDebounced_Run() {
    global _DimReconcilePending
    _DimReconcilePending := false
    Dim_ReconcileAll()
}

Dim_ReconcileDebounced() {
    global _DimReconcilePending
    if (_DimReconcilePending)
        return
    _DimReconcilePending := true
    SetTimer(Dim_ReconcileDebounced_Run, -250)
}

; NOTE (issue #9): DDC_SetValue uses Run() (fire-and-forget) so DDC failures
; are silent — the internal _state may desync from hardware brightness if the
; monitor is sleeping or the DDC/CI bus is busy. Switching to RunWait would
; make hotkeys block. If reliable sync is needed, add an async read-back timer.
DDC_SetValue(target, vcpCode, value) {
    global CMM_EXE, _CMM_OK
    if (!_CMM_OK)
        return false
    if (value < 0)
        value := 0
    else if (value > 100)
        value := 100
    try {
        Run('"' CMM_EXE '" /SetValue "' target '" ' vcpCode ' ' value, , "Hide")
        return true
    } catch {
        return false
    }
}

DDC_SetBrightness(cfg, value) {
    global DDC_VCP_BRIGHTNESS
    return DDC_SetValue(cfg.ddcTarget, DDC_VCP_BRIGHTNESS, value)
}

; FIX #4: Shared helper — replaces duplicated overlay GUI creation in Dim_DDC_Cycle and Dim_SetState
Dim_EnsureAndShowGui(cfg, alpha) {
    if (!cfg._gui) {
        rect := Dim_GetOverlayRect(cfg)
        if !IsObject(rect)
            return

        x := rect.L, y := rect.T, w := rect.R - rect.L, h := rect.B - rect.T
        inset := cfg.HasProp("insetPx") ? cfg.insetPx : 0
        x += inset, y += inset, w -= inset*2, h -= inset*2
        if (w < 1 || h < 1)
            return

        g := Gui("-Caption +ToolWindow +E0x20 -DPIScale")
        g.BackColor := "000000"
        g.Show(Format("x{1} y{2} w{3} h{4} Hide", x, y, w, h))
        cfg._gui := g
    }

    cfg._gui.Show("NA")
    WinSetTransparent(alpha, cfg._gui.Hwnd)
    Dim_ForceTopmost(cfg._gui.Hwnd)
}

Dim_DDC_Cycle(cfg) {
    global _SS_Applying
    if (!_SS_Applying)
        Screensaver_CancelPreDimForUserIntent()

    Screensaver_DisarmIfUserChangedState()

    cfg._state := Mod(cfg._state + 1, cfg.ddcLevels.Length)

    ; ddcLevels and overlayAlpha are always defined on DIM_UP/DIM_DOWN;
    ; HasProp guards are retained for safety if cfg is ever extended
    if (cfg.HasProp("ddcLevels")) {
        lvl := cfg.ddcLevels[cfg._state + 1]
        DDC_SetBrightness(cfg, lvl)
    }

    alpha := 0
    if (cfg.HasProp("overlayAlpha"))
        alpha := cfg.overlayAlpha[cfg._state + 1]

    if (alpha <= 0) {
        if (cfg._gui)
            cfg._gui.Hide()
        return
    }

    ; FIX #4: Use shared helper instead of duplicated GUI creation block
    Dim_EnsureAndShowGui(cfg, alpha)
}

Dim_ReconcileAll() {
    for cfg in [DIM_UP, DIM_DOWN] {
        if (!cfg._gui)
            continue

        rect := Dim_GetOverlayRect(cfg)
        if !IsObject(rect)
            continue

        x := rect.L, y := rect.T, w := rect.R - rect.L, h := rect.B - rect.T
        inset := cfg.HasProp("insetPx") ? cfg.insetPx : 0
        x += inset, y += inset, w -= inset*2, h -= inset*2
        if (w < 1 || h < 1)
            continue

        try WinMove(x, y, w, h, cfg._gui.Hwnd)
        try Dim_ForceTopmost(cfg._gui.Hwnd)
    }
}

Scene_ToggleThirdState() {
    global _SceneThirdState, DIM_UP, DIM_DOWN

    _SceneThirdState := !_SceneThirdState
    targetState := _SceneThirdState ? 2 : 0

    Dim_SetState(DIM_UP, targetState)
    Dim_SetState(DIM_DOWN, targetState)
}

; FIX #5: Shared factory — replaces duplicated black overlay Gui creation
CreateBlackOverlayGui(device, alpha, workArea := false, inset := 0) {
    rect := GetMonitorRectByDevice(device, workArea)
    if !IsObject(rect)
        return 0

    x := rect.L, y := rect.T, w := rect.R - rect.L, h := rect.B - rect.T
    x += inset, y += inset, w -= inset*2, h -= inset*2
    if (w < 1 || h < 1)
        return 0

    g := Gui("-Caption +ToolWindow +E0x20 -DPIScale")
    g.BackColor := "000000"
    g.Show(Format("x{1} y{2} w{3} h{4} NA", x, y, w, h))
    WinSetTransparent(alpha, g.Hwnd)
    Dim_ForceTopmost(g.Hwnd)
    return g
}

AW_OverlayToggle() {
    global _AW_OverlayGui, AW_OVERLAY_ALPHA, AW_OVERLAY_DEVICE, AW_OVERLAY_USEWORKAREA, AW_OVERLAY_INSET

    if (_AW_OverlayGui) {
        if DllCall("user32\IsWindowVisible", "ptr", _AW_OverlayGui.Hwnd)
            _AW_OverlayGui.Hide()
        else
            _AW_OverlayGui.Show("NA")
        return
    }

    ; FIX #5: Use shared factory instead of duplicated Gui creation
    g := CreateBlackOverlayGui(AW_OVERLAY_DEVICE, AW_OVERLAY_ALPHA, AW_OVERLAY_USEWORKAREA, AW_OVERLAY_INSET)
    if !IsObject(g)
        return

    _AW_OverlayGui := g
}

; FIX #13: Reposition AW overlay after display topology changes
AW_OverlayReposition() {
    global _AW_OverlayGui, AW_OVERLAY_DEVICE, AW_OVERLAY_USEWORKAREA, AW_OVERLAY_INSET

    if (!_AW_OverlayGui)
        return

    rect := GetMonitorRectByDevice(AW_OVERLAY_DEVICE, AW_OVERLAY_USEWORKAREA)
    if !IsObject(rect)
        return

    x := rect.L, y := rect.T, w := rect.R - rect.L, h := rect.B - rect.T
    inset := AW_OVERLAY_INSET
    x += inset, y += inset, w -= inset*2, h -= inset*2
    if (w < 1 || h < 1)
        return

    try WinMove(x, y, w, h, _AW_OverlayGui.Hwnd)
    try Dim_ForceTopmost(_AW_OverlayGui.Hwnd)
}

SS_Apply(fn) {
    global _SS_Applying
    _SS_Applying := true
    try fn.Call()
    finally _SS_Applying := false
}

Screensaver_Tick() {
    global SCREENSAVER_IDLE_MS, SS_PREDIM_MS
    global SS_MEDIA_FLOOR_OFFSET_MS
    global _SS_Active, _SS_PreDim
    global _SS_PrevState_UP, _SS_PrevState_DOWN
    global DIM_UP, DIM_DOWN
    global SS_POLL_COARSE_MS, SS_POLL_FAST_MS, SS_FAST_WINDOW_MS, _SS_TimerMode
    global SS_ACTIVE_POLL_MS
    global _SS_MediaWasInhibiting, _SS_IdleFloor

    if (_SS_Active)
        return

    idle := Screensaver_GetIdleMs()

    predimStart := SCREENSAVER_IDLE_MS - SS_PREDIM_MS
    if (predimStart < 0)
        predimStart := 0

    ; --- Clear media idle floor only when user gives REAL input ---
    if (_SS_IdleFloor) {
        rawIdle := Min(IdleMs_System(), IdleMs_MouseMove())
        if (rawIdle < predimStart) {
            _SS_IdleFloor := 0
            _SS_MediaWasInhibiting := false
        }
    }

    ; --- Timer mode switching ---
    near := (idle >= predimStart || idle >= (SCREENSAVER_IDLE_MS - SS_FAST_WINDOW_MS))
    desired := near ? "fast" : "coarse"
    if (desired != _SS_TimerMode) {
        _SS_TimerMode := desired
        SetTimer(Screensaver_Tick, 0)
        SetTimer(Screensaver_Tick, (desired = "fast") ? SS_POLL_FAST_MS : SS_POLL_COARSE_MS)
    }

    ; --- Evaluate Media ---
    mediaPlaying := false
    if (idle >= predimStart) {
        mediaPlaying := Screensaver_IsMediaPlaying()

        if (mediaPlaying) {
            _SS_MediaWasInhibiting := true
        } else if (_SS_MediaWasInhibiting) {
            ; Media just stopped — set floor as if idle started OFFSET ago.
            ; With 5 min offset and 7.5 min predim, that's 2.5 min to dim.
            _SS_IdleFloor := A_TickCount - SS_MEDIA_FLOOR_OFFSET_MS
            _SS_MediaWasInhibiting := false
            idle := Screensaver_GetIdleMs()
        }
    }

    ; --- FULL SAVER trigger ---
    if (idle >= SCREENSAVER_IDLE_MS) {
        if (mediaPlaying)
            return

        if (!_SS_PreDim) {
            _SS_PrevState_UP := DIM_UP._state
            _SS_PrevState_DOWN := DIM_DOWN._state
        }

        SS_Apply(() => (
            Dim_SetState(DIM_UP, 3),
            Dim_SetState(DIM_DOWN, 3)
        ))
        Screensaver_AW_Show()
        Cursor_Hide()
        SS_MicMute_Enter()
        SS_Volume_Enter()

        _SS_Active := true
        _SS_PreDim := false
        _SS_IdleFloor := 0
        _SS_MediaWasInhibiting := false
        SetTimer(Screensaver_WhilePreDim, 0)

        SetTimer(Screensaver_Tick, 0)
        SetTimer(Screensaver_WhileActive, SS_ACTIVE_POLL_MS)

        OLED_PauseWhileScreensaver(true)
        return
    }

    ; --- PRE-DIM window ---
    if (idle >= predimStart) {
        if (mediaPlaying) {
            if (_SS_PreDim) {
                Screensaver_CancelPreDimNow()
            }
            return
        }

        if (!_SS_PreDim) {
            _SS_PrevState_UP := DIM_UP._state
            _SS_PrevState_DOWN := DIM_DOWN._state

            SS_Apply(() => (
                Dim_SetState(DIM_UP, 2),
                Dim_SetState(DIM_DOWN, 2)
            ))

            _SS_PreDim := true
            SetTimer(Screensaver_WhilePreDim, SS_PREDIM_POLL_MS)
        }
        return
    }

    ; --- RESTORE FALLBACK ---
    if (_SS_PreDim) {
        SS_Apply(() => (
            Dim_SetState(DIM_UP, _SS_PrevState_UP),
            Dim_SetState(DIM_DOWN, _SS_PrevState_DOWN)
        ))
        _SS_PreDim := false
        SetTimer(Screensaver_WhilePreDim, 0)
    }
}

Screensaver_WhileActive(*) {
    global _SS_Active, _SS_GraceUntil, _SS_ManuallyTriggered
    global _SS_LastMouseMoveTick, _SS_LastMouseX, _SS_LastMouseY
    static wakeCount := 0
    static needBaseline := true

    if (!_SS_Active) {
        wakeCount := 0
        needBaseline := true
        SetTimer(Screensaver_WhileActive, 0)
        return
    }

    ; During grace period (manual trigger), ignore mouse/gamepad wake.
    ; Esc still works — it calls Screensaver_Exit() directly via EscHandler.
    if (A_TickCount < _SS_GraceUntil)
        return

    ; First tick after activation (or after grace expires): re-baseline mouse
    ; position to absorb drift from cursor parking / DWM recomposition.
    if (needBaseline) {
        MouseGetPos(&_SS_LastMouseX, &_SS_LastMouseY)
        _SS_LastMouseMoveTick := A_TickCount
        wakeCount := 0
        needBaseline := false
        return
    }

    ; When manually triggered, only wake on actual mouse movement — games
    ; generate constant synthetic input that resets GetLastInputInfo.
    ; Esc is handled separately by EscHandler.
    wakeDetected := _SS_ManuallyTriggered
        ? (IdleMs_MouseMove() < 200)
        : (IdleMs_System() < 200 || IdleMs_MouseMove() < 200)

    if (wakeDetected) {
        ; Require 2 consecutive active readings to exit — a single spurious
        ; tick (e.g., DWM recomposition, synthetic input) won't kill it.
        wakeCount++
        if (wakeCount >= 2) {
            wakeCount := 0
            needBaseline := true
            Screensaver_Exit()
            SetTimer(Screensaver_WhileActive, 0)
        }
    } else {
        wakeCount := 0
    }
}

Screensaver_GetIdleMs() {
    global SCREENSAVER_MOUSE_FALLBACK, _SS_IdleFloor

    ; FIX #15: Use built-in variadic Min() instead of manual ternary chains
    idleSys := IdleMs_System()
    idlePad := IdleMs_Gamepad()

    raw := SCREENSAVER_MOUSE_FALLBACK
        ? Min(idleSys, idlePad, IdleMs_MouseMove())
        : Min(idleSys, idlePad)

    ; Cap effective idle so it can't exceed time since media stopped inhibiting.
    ; When _SS_IdleFloor is 0 (no media inhibit happened), this is a no-op
    ; because A_TickCount - 0 is always larger than raw idle.
    if (_SS_IdleFloor) {
        maxIdle := A_TickCount - _SS_IdleFloor
        if (raw > maxIdle)
            raw := maxIdle
    }
    return raw
}

IdleMs_System() {
    static lii := Buffer(8, 0)
    NumPut("uint", 8, lii, 0)

    if !DllCall("user32\GetLastInputInfo", "ptr", lii.Ptr, "int")
        return 0

    last32 := NumGet(lii, 4, "uint")
    now64  := DllCall("kernel32\GetTickCount64", "uint64")
    now32  := now64 & 0xFFFFFFFF

    delta := (now32 - last32) & 0xFFFFFFFF
    return delta
}

IdleMs_MouseMove() {
    global _SS_LastMouseMoveTick, _SS_LastMouseX, _SS_LastMouseY

    MouseGetPos(&mx, &my)
    if (mx != _SS_LastMouseX || my != _SS_LastMouseY) {
        _SS_LastMouseX := mx
        _SS_LastMouseY := my
        _SS_LastMouseMoveTick := A_TickCount
    }
    return A_TickCount - _SS_LastMouseMoveTick
}

IdleMs_Gamepad() {
    global _SS_LastGamepadTick
    static hXInput := DllCall("LoadLibrary", "Str", "xinput1_4.dll", "Ptr")
    static state := Buffer(16, 0)

    if (!hXInput)
        return A_TickCount

    if (DllCall("xinput1_4\XInputGetState", "UInt", 0, "Ptr", state) == 0) {
        ; FIX #10: Use dwPacketNumber as a fast-path — if unchanged, skip
        ; the deadzone computation entirely. Only when the OS reports a state
        ; change do we apply deadzones and compare the filtered values.
        pktNum := NumGet(state, 0, "UInt")
        static lastPktNum := 0

        if (pktNum != lastPktNum) {
            lastPktNum := pktNum

            buttons := NumGet(state, 4, "UShort")
            lt := NumGet(state, 6, "UChar")
            rt := NumGet(state, 7, "UChar")
            lx := NumGet(state, 8, "Short")
            ly := NumGet(state, 10, "Short")
            rx := NumGet(state, 12, "Short")
            ry := NumGet(state, 14, "Short")

            lx := Abs(lx) > 6000 ? lx : 0
            ly := Abs(ly) > 6000 ? ly : 0
            rx := Abs(rx) > 6000 ? rx : 0
            ry := Abs(ry) > 6000 ? ry : 0

            currentStr := buttons "|" lt "|" rt "|" lx "|" ly "|" rx "|" ry
            static lastStr := ""

            if (currentStr != lastStr) {
                if (lastStr != "")
                    _SS_LastGamepadTick := A_TickCount
                lastStr := currentStr
            }
        }
    }
    return A_TickCount - _SS_LastGamepadTick
}

Screensaver_CancelPreDimForUserIntent() {
    global _SS_PreDim, _SS_Active
    global _SS_PrevState_UP, _SS_PrevState_DOWN
    global DIM_UP, DIM_DOWN

    if (_SS_PreDim && !_SS_Active) {
        ; FIX #3: Only cancel the pre-dim flag. Do NOT overwrite
        ; _SS_PrevState_UP/DOWN here — they already hold the correct
        ; user state from when pre-dim was entered. The current _state
        ; values are the pre-dim levels (state 2), not what the user had.
        _SS_PreDim := false
        SetTimer(Screensaver_WhilePreDim, 0)
    }
}

Screensaver_DisarmIfUserChangedState() {
    global _SS_Active, _SS_ManuallyTriggered, DIM_UP, DIM_DOWN
    if (!_SS_Active)
        return

    if (DIM_UP._state != 3 || DIM_DOWN._state != 3) {
        Screensaver_AW_Hide()
        Cursor_Show()
        SS_MicMute_Exit()
        SS_Volume_Exit()
        _SS_Active := false
        _SS_ManuallyTriggered := false
        OLED_PauseWhileScreensaver(false)
        SetTimer(Screensaver_WhileActive, 0)
    }
}

; System-wide cursor hide/show.
; 1. Replaces all system cursors with blank ones (handles normal apps).
; 2. Parks the OS cursor off-screen (handles games with custom cursors —
;    they track OS cursor position, so parking it hides their sprite too).
; Cursor position is saved and restored on show.

global _CursorSavedX := 0
global _CursorSavedY := 0

Cursor_Hide() {
    global _CursorSavedX, _CursorSavedY
    static cursorIds := [
        32512,  ; OCR_NORMAL       (arrow)
        32513,  ; OCR_IBEAM        (text select)
        32514,  ; OCR_WAIT         (hourglass)
        32515,  ; OCR_CROSS        (crosshair)
        32516,  ; OCR_UP           (up arrow)
        32642,  ; OCR_SIZENWSE
        32643,  ; OCR_SIZENESW
        32644,  ; OCR_SIZEWE
        32645,  ; OCR_SIZENS
        32646,  ; OCR_SIZEALL
        32648,  ; OCR_NO           (slashed circle)
        32649,  ; OCR_HAND         (hand)
        32650   ; OCR_APPSTARTING  (arrow+hourglass)
    ]

    ; Save current position for restore
    MouseGetPos(&_CursorSavedX, &_CursorSavedY)

    ; Replace system cursors with blank ones
    andMask := Buffer(4, 0xFF)
    xorMask := Buffer(4, 0x00)

    for id in cursorIds {
        blank := DllCall("user32\CreateCursor", "ptr", 0
            , "int", 0, "int", 0, "int", 1, "int", 1
            , "ptr", andMask.Ptr, "ptr", xorMask.Ptr, "ptr")
        if (blank)
            DllCall("user32\SetSystemCursor", "ptr", blank, "uint", id)
    }

    ; Park cursor at center of primary monitor (always at 0,0 origin).
    ; SM_CXSCREEN=0, SM_CYSCREEN=1
    pw := DllCall("user32\GetSystemMetrics", "int", 0, "int")
    ph := DllCall("user32\GetSystemMetrics", "int", 1, "int")
    DllCall("user32\SetCursorPos", "int", pw // 2, "int", ph // 2)
}
Cursor_Show() {
    global _CursorSavedX, _CursorSavedY

    ; Restore cursor position first (before restoring visible cursors)
    DllCall("user32\SetCursorPos", "int", _CursorSavedX, "int", _CursorSavedY)

    ; SPI_SETCURSORS (0x0057) reloads all system cursors from the registry
    DllCall("user32\SystemParametersInfoW", "uint", 0x0057, "uint", 0, "ptr", 0, "uint", 0)
}

Screensaver_IsMediaPlaying() {
    global SS_MEDIA_INHIBIT, SS_MEDIA_PROCS, SS_MEDIA_NAME_NEEDLES
    global SS_MEDIA_HOLD_MS, _SS_MediaHoldUntil

    if (!SS_MEDIA_INHIBIT)
        return false

    now := A_TickCount
    if (now < _SS_MediaHoldUntil)
        return true

    if (!Screensaver_IsTargetMediaProcessRunning())
        return false

    for sess in Media_EnumerateAudioSessions_ConsoleRole() {
        if (sess.State != 1 || sess.Muted)
            continue

        if (sess.PID) {
            exe := GetExeNameFromPid(sess.PID)
            if (exe != "" && SS_MEDIA_PROCS.Has(exe)) {
                _SS_MediaHoldUntil := now + SS_MEDIA_HOLD_MS
                return true
            }
        }

        dn := sess.DisplayName
        if (dn != "") {
            for _, needle in SS_MEDIA_NAME_NEEDLES {
                if InStr(dn, needle) {
                    _SS_MediaHoldUntil := now + SS_MEDIA_HOLD_MS
                    return true
                }
            }
        }
    }
    return false
}

Screensaver_IsTargetMediaProcessRunning() {
    global SS_MEDIA_PROCS
    for procName, _ in SS_MEDIA_PROCS {
        if (ProcessExist(procName))
            return true
    }
    return false
}

Media_EnumerateAudioSessions_ConsoleRole() {
    sessions := []
    seen := Map()

    ; FIX #5/#21: Use the shared singleton enumerator (GetMMDeviceEnumerator)
    ; so that all audio functions share the same instance. The previous
    ; local static cache could diverge from the rest of the audio subsystem.
    devEnum := GetMMDeviceEnumerator()
    if (!devEnum)
        return sessions

    ; Cache GUID buffers — avoids repeated CLSIDFromString on every call
    static iidMgr2 := GUID("{77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F}")
    static iidMgr1 := GUID("{BFA971F1-4D5E-40BB-935E-967039BFBEE4}")

    for _, role in [0, 1] {
        try {
            devPtr := 0
            ComCall(4, devEnum, "int", 0, "int", role, "ptr*", &devPtr) ; IMMDeviceEnumerator::GetDefaultAudioEndpoint
            dev := ComValue(13, devPtr)

            mgr := 0
            try {
                p := 0
                ComCall(3, dev, "ptr", iidMgr2.Ptr, "uint", 23, "ptr", 0, "ptr*", &p) ; IMMDevice::Activate (IAudioSessionManager2)
                mgr := ComValue(13, p)
            } catch {
                p := 0
                ComCall(3, dev, "ptr", iidMgr1.Ptr, "uint", 23, "ptr", 0, "ptr*", &p) ; IMMDevice::Activate (IAudioSessionManager)
                mgr := ComValue(13, p)
            }

            enumPtr := 0
            ComCall(5, mgr, "ptr*", &enumPtr) ; IAudioSessionManager2::GetSessionEnumerator
            enum := ComValue(13, enumPtr)

            count := 0
            ComCall(3, enum, "int*", &count) ; IAudioSessionEnumerator::GetCount

            Loop count {
                try {
                    idx := A_Index - 1
                    ctrlPtr := 0
                    ComCall(4, enum, "int", idx, "ptr*", &ctrlPtr) ; IAudioSessionEnumerator::GetSession
                    ctrl := ComValue(13, ctrlPtr)

                    st := 0
                    try ComCall(3, ctrl, "int*", &st) ; IAudioSessionControl::GetState

                    pid := 0
                    try {
                        ctrl2 := ComObjQuery(ctrl, "{BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D}")
                        ComCall(14, ctrl2, "uint*", &pid) ; IAudioSessionControl2::GetProcessId
                    } catch {
                        pid := 0
                    }

                    dn := ""
                    try {
                        pName := 0
                        ComCall(4, ctrl, "ptr*", &pName) ; IAudioSessionControl::GetDisplayName
                        if (pName) {
                            dn := StrGet(pName, "UTF-16")
                            DllCall("ole32\CoTaskMemFree", "ptr", pName)
                        }
                    } catch {
                        dn := ""
                    }

                    muted := 0
                    try {
                        sav := ComObjQuery(ctrl, "{87CE5498-68D6-44E5-9215-6DA47EF883D8}")
                        ComCall(6, sav, "int*", &muted) ; ISimpleAudioVolume::GetMute
                    } catch {
                        muted := 0
                    }

                    key := pid "|" dn
                    if (!seen.Has(key)) {
                        seen[key] := true
                        sessions.Push({ PID: pid, State: st, Muted: muted, DisplayName: dn })
                    }
                } catch {
                    continue
                }
            }
        } catch {
        }
    }
    return sessions
}

Screensaver_CancelPreDimNow() {
    global _SS_PreDim, _SS_PrevState_UP, _SS_PrevState_DOWN
    global DIM_UP, DIM_DOWN

    if (!_SS_PreDim)
        return

    SS_Apply(() => (
        Dim_SetState(DIM_UP, _SS_PrevState_UP),
        Dim_SetState(DIM_DOWN, _SS_PrevState_DOWN)
    ))
    _SS_PreDim := false
    SetTimer(Screensaver_WhilePreDim, 0)
}

Screensaver_WhilePreDim(*) {
    global _SS_PreDim, _SS_Active

    if (!_SS_PreDim || _SS_Active) {
        SetTimer(Screensaver_WhilePreDim, 0)
        return
    }

    ; FIX #2: Use the unified idle getter (covers mouse + gamepad + system)
    ; so that any input source cancels the pre-dim, consistent with the rest
    ; of the screensaver logic (was: IdleMs_System() only)
    if (Screensaver_GetIdleMs() < 200) {
        Screensaver_CancelPreDimNow()
    }
}

GetExeNameFromPid(pid) {
    static PROCESS_QUERY_LIMITED_INFORMATION := 0x1000
    static MAX_PATH := 260
    static buf := Buffer((MAX_PATH + 1) * 2, 0)

    h := DllCall("kernel32\OpenProcess", "uint", PROCESS_QUERY_LIMITED_INFORMATION, "int", false, "uint", pid, "ptr")
    if (!h)
        return ""

    try {
        size := MAX_PATH + 1
        ok := DllCall("kernel32\QueryFullProcessImageNameW", "ptr", h, "uint", 0, "ptr", buf.Ptr, "uint*", &size, "int")
        if (!ok)
            return ""
        full := StrGet(buf, size, "UTF-16")
        SplitPath(full, &name)
        return name
    } finally {
        DllCall("kernel32\CloseHandle", "ptr", h)
    }
}

Screensaver_AW_Show() {
    global _SS_AW_Gui, AW_OVERLAY_DEVICE, AW_OVERLAY_USEWORKAREA, AW_OVERLAY_INSET
    global SCREENSAVER_AW_ALPHA

    if (_SS_AW_Gui)
        return

    ; FIX #5: Use shared factory instead of duplicated Gui creation
    g := CreateBlackOverlayGui(AW_OVERLAY_DEVICE, SCREENSAVER_AW_ALPHA, AW_OVERLAY_USEWORKAREA, AW_OVERLAY_INSET)
    if !IsObject(g)
        return

    _SS_AW_Gui := g
}

Screensaver_AW_Hide() {
    global _SS_AW_Gui
    if (_SS_AW_Gui) {
        try _SS_AW_Gui.Destroy()
        _SS_AW_Gui := 0
    }
}

Screensaver_EscHandler(*) {
    global _SS_Active, _SS_PreDim
    if (_SS_Active) {
        Screensaver_Exit()
        return
    }
    if (_SS_PreDim) {
        Screensaver_CancelPreDimNow()
        return
    }
}

Screensaver_ManualTrigger() {
    global _SS_Active, _SS_PreDim, _SS_GraceUntil, _SS_ManuallyTriggered, SS_GRACE_MS
    global _SS_PrevState_UP, _SS_PrevState_DOWN
    global DIM_UP, DIM_DOWN
    global SS_ACTIVE_POLL_MS

    if (_SS_Active)
        return

    ; Save current dim states for later restore
    if (!_SS_PreDim) {
        _SS_PrevState_UP := DIM_UP._state
        _SS_PrevState_DOWN := DIM_DOWN._state
    }

    SS_Apply(() => (
        Dim_SetState(DIM_UP, 3),
        Dim_SetState(DIM_DOWN, 3)
    ))
    Screensaver_AW_Show()
    Cursor_Hide()
    SS_MicMute_Enter()
    SS_Volume_Enter()

    _SS_Active := true
    _SS_PreDim := false
    _SS_ManuallyTriggered := true
    _SS_GraceUntil := A_TickCount + SS_GRACE_MS
    SetTimer(Screensaver_WhilePreDim, 0)

    SetTimer(Screensaver_Tick, 0)
    SetTimer(Screensaver_WhileActive, SS_ACTIVE_POLL_MS)

    OLED_PauseWhileScreensaver(true)
}

; ---- Screensaver mic mute ----
; Mutes the target mic when the screensaver activates and restores it on exit.
; Only acts if the mic was live (unmuted) — if already muted, it's a no-op.

SS_MicMute_Enter() {
    global SS_MIC_MUTE, _SS_MicWasLive, _MicSavedVolume, MIC_WARN_ENABLE

    if (!SS_MIC_MUTE)
        return

    _SS_MicWasLive := false

    epVol := GetCaptureEndpointVolumeByName(TARGET_MIC_NAME)
    if (!epVol)
        return

    vol := 0.0
    try ComCall(9, epVol, "float*", &vol)
    catch
        return

    if (vol < 0.0005)
        return  ; Already muted — don't touch

    _MicSavedVolume := vol
    _SS_MicWasLive := true

    ; Mute: drop to 0.001% like ToggleTargetMicMute
    try ComCall(7, epVol, "float", 0.00001, "ptr", 0)
    try ComCall(14, epVol, "int", 0, "ptr", 0)

    ; Start the mute warning so it's ready if we unmute on exit
    if (MIC_WARN_ENABLE)
        MicWarn_Start()
}

SS_MicMute_Exit() {
    global SS_MIC_MUTE, _SS_MicWasLive, _MicSavedVolume, MIC_WARN_ENABLE

    if (!SS_MIC_MUTE || !_SS_MicWasLive)
        return

    _SS_MicWasLive := false

    epVol := GetCaptureEndpointVolumeByName(TARGET_MIC_NAME)
    if (!epVol)
        return

    restoreVol := (_MicSavedVolume > 0.0005) ? _MicSavedVolume : 1.0
    try ComCall(7, epVol, "float", restoreVol, "ptr", 0)

    if (MIC_WARN_ENABLE)
        SetTimer(MicWarn_Tick, 0)
}

; ---- Screensaver volume reduction ----
; Lowers master volume when the screensaver activates, restores on exit.

SS_Volume_Enter() {
    global SS_VOL_REDUCE, SS_VOL_REDUCE_PCT, _SS_SavedVolume

    if (!SS_VOL_REDUCE)
        return

    epVol := SS_GetRenderEndpointVolume()
    if (!epVol)
        return

    vol := 0.0
    try ComCall(9, epVol, "float*", &vol)  ; IAudioEndpointVolume::GetMasterVolumeLevelScalar
    catch
        return

    _SS_SavedVolume := vol
    target := SS_VOL_REDUCE_PCT / 100.0

    ; Only reduce if current volume is above target
    if (vol > target)
        try ComCall(7, epVol, "float", target, "ptr", 0)  ; SetMasterVolumeLevelScalar
}

SS_Volume_Exit() {
    global SS_VOL_REDUCE, _SS_SavedVolume

    if (!SS_VOL_REDUCE || _SS_SavedVolume < 0)
        return

    epVol := SS_GetRenderEndpointVolume()
    if (!epVol) {
        _SS_SavedVolume := -1
        return
    }

    try ComCall(7, epVol, "float", _SS_SavedVolume, "ptr", 0)  ; SetMasterVolumeLevelScalar
    _SS_SavedVolume := -1
}

SS_GetRenderEndpointVolume() {
    static iidVol := GUID("{5CDF2C82-841E-4546-9722-0CF74078229A}")

    try {
        devEnum := GetMMDeviceEnumerator()
        devPtr := 0
        ComCall(4, devEnum, "int", 0, "int", 1, "ptr*", &devPtr)  ; GetDefaultAudioEndpoint(render, multimedia)
        dev := ComValue(13, devPtr)

        epPtr := 0
        ComCall(3, dev, "ptr", iidVol.Ptr, "uint", 23, "ptr", 0, "ptr*", &epPtr)  ; Activate(IAudioEndpointVolume)
        return ComValue(13, epPtr)
    } catch {
        return 0
    }
}

Screensaver_Exit() {
    global _SS_Active, _SS_PrevState_UP, _SS_PrevState_DOWN, _SS_PreDim
    global _SS_GraceUntil, _SS_ManuallyTriggered
    global DIM_UP, DIM_DOWN
    global SS_POLL_COARSE_MS, _SS_TimerMode

    if (!_SS_Active)
        return

    SS_Apply(() => (
        Dim_SetState(DIM_UP, _SS_PrevState_UP),
        Dim_SetState(DIM_DOWN, _SS_PrevState_DOWN)
    ))

    Screensaver_AW_Hide()
    Cursor_Show()
    SS_MicMute_Exit()
    SS_Volume_Exit()

    _SS_Active := false
    _SS_PreDim := false
    _SS_GraceUntil := 0
    _SS_ManuallyTriggered := false
    _SS_TimerMode := "coarse"
    SetTimer(Screensaver_Tick, SS_POLL_COARSE_MS)
    SetTimer(Screensaver_WhileActive, 0)

    OLED_PauseWhileScreensaver(false)
}

Dim_SetState(cfg, state) {
    global _SS_Applying
    if (!_SS_Applying)
        Screensaver_CancelPreDimForUserIntent()

    Screensaver_DisarmIfUserChangedState()

    if (state < 0)
        state := 0
    else if (state > 3)
        state := 3

    cfg._state := state

    ; ddcLevels and overlayAlpha are always defined on DIM_UP/DIM_DOWN;
    ; HasProp guards are retained for safety if cfg is ever extended
    if (cfg.HasProp("ddcLevels")) {
        lvl := cfg.ddcLevels[cfg._state + 1]
        DDC_SetBrightness(cfg, lvl)
    }

    alpha := 0
    if (cfg.HasProp("overlayAlpha"))
        alpha := cfg.overlayAlpha[cfg._state + 1]

    if (alpha <= 0) {
        if (cfg._gui)
            cfg._gui.Hide()
        return
    }

    ; FIX #4: Use shared helper instead of duplicated GUI creation block
    Dim_EnsureAndShowGui(cfg, alpha)
}

; =====================================================================
; PLAYBACK DEVICE TOGGLE
; =====================================================================

TogglePlaybackDevice() {
    curId := GetDefaultPlaybackDeviceId()
    if (!curId) {
        ShowOSD("[?]", AUDIO_SWITCH_TOOLTIP_MS)
        return
    }

    idSpk := GetPlaybackDeviceIdByNeedles(DEVICE_SPEAKERS_NEEDLE, DEVICE_SPEAKERS_HINT)
    idHp  := GetPlaybackDeviceIdByNeedles(DEVICE_HEADPHONES_NEEDLE, DEVICE_HEADPHONES_HINT)

    if (!idSpk || !idHp) {
        ShowOSD("Device not found", AUDIO_SWITCH_TOOLTIP_MS)
        return
    }

    nextId := (curId = idHp) ? idSpk : idHp
    if !SetDefaultPlaybackDeviceById(nextId) {
        ShowOSD("Switch failed", AUDIO_SWITCH_TOOLTIP_MS)
        return
    }

    ShowOSD((nextId = idSpk) ? "🔊 Speakers" : "🎧 Headphones", AUDIO_SWITCH_TOOLTIP_MS)
}

GetDefaultPlaybackDeviceId() {
    ; FIX #6: Use shared singleton enumerator
    devEnum := GetMMDeviceEnumerator()
    devPtr := 0
    ComCall(4, devEnum, "int", 0, "int", 1, "ptr*", &devPtr) ; IMMDeviceEnumerator::GetDefaultAudioEndpoint (render, multimedia)
    dev := ComValue(13, devPtr)

    idPtr := 0
    ComCall(5, dev, "ptr*", &idPtr) ; IMMDevice::GetId
    id := StrGet(idPtr, "UTF-16")
    DllCall("ole32\CoTaskMemFree", "ptr", idPtr)
    return id
}

GetPlaybackDeviceIdByNeedles(needle1, needle2) {
    ; FIX #6: Use shared singleton enumerator
    devEnum := GetMMDeviceEnumerator()

    collPtr := 0
    ComCall(3, devEnum, "int", 0, "uint", 1, "ptr*", &collPtr) ; IMMDeviceEnumerator::EnumAudioEndpoints (render, active)
    coll := ComValue(13, collPtr)

    count := 0
    ComCall(3, coll, "uint*", &count) ; IMMDeviceCollection::GetCount

    Loop count {
        idx := A_Index - 1
        devPtr := 0
        ComCall(4, coll, "uint", idx, "ptr*", &devPtr) ; IMMDeviceCollection::Item
        dev := ComValue(13, devPtr)

        friendly := GetDeviceFriendlyName(dev)
        if (friendly = "")
            continue

        if (InStr(friendly, needle1) && InStr(friendly, needle2)) {
            idPtr := 0
            ComCall(5, dev, "ptr*", &idPtr) ; IMMDevice::GetId
            id := StrGet(idPtr, "UTF-16")
            DllCall("ole32\CoTaskMemFree", "ptr", idPtr)
            return id
        }
    }
    return ""
}

SetDefaultPlaybackDeviceById(devId) {
    try {
        pc := ComObject("{870AF99C-171D-4F9E-AF0D-E63DF40C2BC9}", "{F8679F50-850A-41CF-9C72-430F290290C8}")
        ComCall(13, pc, "wstr", devId, "int", 0) ; IPolicyConfig::SetDefaultEndpoint (console)
        ComCall(13, pc, "wstr", devId, "int", 1) ; IPolicyConfig::SetDefaultEndpoint (multimedia)
        ComCall(13, pc, "wstr", devId, "int", 2) ; IPolicyConfig::SetDefaultEndpoint (communications)
        return true
    } catch {
        return false
    }
}

; =====================================================================
; TARGET MIC MUTE (1% WORKAROUND) & WARNING ENGINE
; =====================================================================

RefreshMicPointers() {
    global _MicVol, _MicMeter, TARGET_MIC_NAME
    static iidVol   := GUID("{5CDF2C82-841E-4546-9722-0CF74078229A}")
    static iidMeter := GUID("{C02216F6-8C67-4B5B-9D00-D008E73E0064}")

    _MicVol := 0
    _MicMeter := 0

    try {
        ; FIX #6: Use shared singleton enumerator
        devEnum := GetMMDeviceEnumerator()
        collPtr := 0
        ComCall(3, devEnum, "int", 1, "uint", 1, "ptr*", &collPtr) ; IMMDeviceEnumerator::EnumAudioEndpoints (capture, active)
        coll := ComValue(13, collPtr)

        count := 0
        ComCall(3, coll, "uint*", &count) ; IMMDeviceCollection::GetCount

        Loop count {
            idx := A_Index - 1
            devPtr := 0
            ComCall(4, coll, "uint", idx, "ptr*", &devPtr) ; IMMDeviceCollection::Item
            dev := ComValue(13, devPtr)

            friendly := GetDeviceFriendlyName(dev)
            if (friendly != "" && InStr(friendly, TARGET_MIC_NAME)) {
                epPtr := 0
                ComCall(3, dev, "ptr", iidVol.Ptr, "uint", 23, "ptr", 0, "ptr*", &epPtr) ; IMMDevice::Activate (IAudioEndpointVolume)
                _MicVol := ComValue(13, epPtr)

                mPtr := 0
                ComCall(3, dev, "ptr", iidMeter.Ptr, "uint", 23, "ptr", 0, "ptr*", &mPtr) ; IMMDevice::Activate (IAudioMeterInformation)
                _MicMeter := ComValue(13, mPtr)
                break
            }
        }
    }
}

; Arm the mic-warning poller with an initial grace period. Seeds
; _MicWarnLastTick into the future so the cooldown check (now - last > cooldown)
; only passes after (GRACE_MULT × cooldown) of wall-clock time. Used at every
; transition into "mic is muted" state — startup, screensaver mute, manual mute.
MicWarn_Start() {
    global MIC_WARN_ENABLE, MIC_WARN_POLL_MS, MIC_WARN_COOLDOWN_MS
    global MIC_WARN_GRACE_MULT, _MicWarnLastTick

    if (!MIC_WARN_ENABLE)
        return

    extra := Integer(MIC_WARN_COOLDOWN_MS * (MIC_WARN_GRACE_MULT - 1))
    _MicWarnLastTick := A_TickCount + extra
    SetTimer(MicWarn_Tick, MIC_WARN_POLL_MS)
}

MicWarn_Tick() {
    global _MicVol, _MicMeter
    global MIC_WARN_THRESHOLD, MIC_WARN_COOLDOWN_MS, _MicWarnLastTick, MIC_SOUND_WARN

    if (!_MicVol || !_MicMeter) {
        RefreshMicPointers()
        if (!_MicVol) {
            SetTimer(MicWarn_Tick, 0)
            return
        }
    }

    vol := 0.0
    try ComCall(9, _MicVol, "float*", &vol) ; IAudioEndpointVolume::GetMasterVolumeLevelScalar
    catch {
        _MicVol := 0
        return
    }

    peak := 0.0
    try ComCall(3, _MicMeter, "float*", &peak) ; IAudioMeterInformation::GetPeakValue
    catch {
        _MicMeter := 0
        return
    }

    if (peak > MIC_WARN_THRESHOLD) {
        now := A_TickCount
        if (now - _MicWarnLastTick > MIC_WARN_COOLDOWN_MS) {
            _MicWarnLastTick := now
            PlayNotify(MIC_SOUND_WARN)
            ShowOSD("⚠️ MIC MUTED", 800)
        }
    }
}

ToggleTargetMicMute() {
    global MIC_WARN_ENABLE, MIC_WARN_POLL_MS, _MicSavedVolume

    epVol := GetCaptureEndpointVolumeByName(TARGET_MIC_NAME)
    if !epVol {
        ShowOSD("Mic not found", MIC_MUTE_TOOLTIP_MS)
        return
    }

    ; FIX #1: Guard the ComCall — device may disconnect between calls
    vol := 0.0
    try ComCall(9, epVol, "float*", &vol) ; IAudioEndpointVolume::GetMasterVolumeLevelScalar
    catch {
        ShowOSD("Mic read error", MIC_MUTE_TOOLTIP_MS)
        return
    }

    isMuted := (vol < 0.0005)

    if (isMuted) {
        restoreVol := (IsSet(_MicSavedVolume) && _MicSavedVolume > 0.0005) ? _MicSavedVolume : 1.0
        ComCall(7, epVol, "float", restoreVol, "ptr", 0) ; IAudioEndpointVolume::SetMasterVolumeLevelScalar
        PlayNotify(MIC_SOUND_UNMUTE)
        ShowOSD("◎ LIVE", MIC_MUTE_TOOLTIP_MS)

        if (MIC_WARN_ENABLE)
            SetTimer(MicWarn_Tick, 0)
    } else {
        _MicSavedVolume := vol

        ; Drop to exactly 0.001% (0.00001)
        ComCall(7, epVol, "float", 0.00001, "ptr", 0)  ; IAudioEndpointVolume::SetMasterVolumeLevelScalar
        ComCall(14, epVol, "int", 0, "ptr", 0)          ; IAudioEndpointVolume::SetMute

        PlayNotify(MIC_SOUND_MUTE)
        ShowOSD("⛔ MUTED", MIC_MUTE_TOOLTIP_MS)

        if (MIC_WARN_ENABLE)
            MicWarn_Start()
    }
}

GetCaptureEndpointVolumeByName(nameNeedle) {
    static iidVol := GUID("{5CDF2C82-841E-4546-9722-0CF74078229A}")

    if (nameNeedle = "")
        return 0

    ; FIX #6: Use shared singleton enumerator
    devEnum := GetMMDeviceEnumerator()

    collPtr := 0
    ComCall(3, devEnum, "int", 1, "uint", 1, "ptr*", &collPtr) ; IMMDeviceEnumerator::EnumAudioEndpoints (capture, active)
    coll := ComValue(13, collPtr)

    count := 0
    ComCall(3, coll, "uint*", &count) ; IMMDeviceCollection::GetCount

    Loop count {
        idx := A_Index - 1
        devPtr := 0
        ComCall(4, coll, "uint", idx, "ptr*", &devPtr) ; IMMDeviceCollection::Item
        dev := ComValue(13, devPtr)

        friendly := GetDeviceFriendlyName(dev)
        if (friendly != "" && InStr(friendly, nameNeedle)) {
            epPtr := 0
            ComCall(3, dev, "ptr", iidVol.Ptr, "uint", 23, "ptr", 0, "ptr*", &epPtr) ; IMMDevice::Activate (IAudioEndpointVolume)
            return ComValue(13, epPtr)
        }
    }
    return 0
}

; =====================================================================
; VOICEMIXER
; =====================================================================

Voicemix_StepApply(dir) {
    cur := Voicemix_GetReferenceVolumePercent()
    next := (dir = "down") ? Voicemix_NextLowerStep(cur) : Voicemix_NextHigherStep(cur)
    if (next = "")
        return

    Voicemix_SetAppsVolumePercent(next)

    ; FIX #8: Avoid a second full COM session enumeration just to display the OSD.
    ; The target was just set to `next`, so show it directly.
    ShowOSD(next "%", VOICEMIX_TOOLTIP_MS)
}

Voicemix_GetReferenceVolumePercent() {
    vols := Voicemix_GetAppsVolumePercents()
    if (vols.Length = 0)
        return 100
    maxv := 0
    for v in vols
        maxv := (v > maxv) ? v : maxv
    return maxv
}

Voicemix_NextLowerStep(cur) {
    global VOICEMIX_STEPS
    if (cur <= VOICEMIX_STEPS[VOICEMIX_STEPS.Length])
        return VOICEMIX_STEPS[VOICEMIX_STEPS.Length]
    if (cur >= VOICEMIX_STEPS[1])
        return VOICEMIX_STEPS[2]

    for i, s in VOICEMIX_STEPS {
        if (cur = s)
            return (i < VOICEMIX_STEPS.Length) ? VOICEMIX_STEPS[i+1] : VOICEMIX_STEPS[VOICEMIX_STEPS.Length]
        if (cur < s)
            continue
        else
            return s
    }
    return VOICEMIX_STEPS[VOICEMIX_STEPS.Length]
}

Voicemix_NextHigherStep(cur) {
    global VOICEMIX_STEPS
    if (cur >= VOICEMIX_STEPS[1])
        return VOICEMIX_STEPS[1]
    if (cur <= VOICEMIX_STEPS[VOICEMIX_STEPS.Length])
        return VOICEMIX_STEPS[VOICEMIX_STEPS.Length - 1]

    for i, s in VOICEMIX_STEPS {
        if (cur = s)
            return (i > 1) ? VOICEMIX_STEPS[i-1] : VOICEMIX_STEPS[1]
        if (cur > s)
            return (i > 1) ? VOICEMIX_STEPS[i-1] : VOICEMIX_STEPS[1]
    }
    return VOICEMIX_STEPS[1]
}

Voicemix_GetAppsVolumePercents() {
    global VOICEMIX_TARGET_PROCS
    vols := []

    for sess in Voicemix_EnumerateAudioSessions() {
        pid := sess.PID
        if (pid = 0)
            continue

        name := ""
        try name := StrLower(ProcessGetName(pid))
        catch
            continue

        if !VOICEMIX_TARGET_PROCS.Has(name)
            continue

        vols.Push(Round(sess.GetVolume() * 100))
    }
    return vols
}

Voicemix_SetAppsVolumePercent(pct) {
    global VOICEMIX_TARGET_PROCS
    v := pct / 100.0
    if (v < 0)
        v := 0
    else if (v > 1)
        v := 1

    for sess in Voicemix_EnumerateAudioSessions() {
        pid := sess.PID
        if (pid = 0)
            continue

        name := ""
        try name := StrLower(ProcessGetName(pid))
        catch
            continue

        if !VOICEMIX_TARGET_PROCS.Has(name)
            continue

        sess.SetVolume(v)
    }
}

Voicemix_EnumerateAudioSessions() {
    sessions := []

    ; FIX #6: Use shared singleton enumerator
    devEnum := GetMMDeviceEnumerator()
    devPtr := 0
    ComCall(4, devEnum, "int", 0, "int", 1, "ptr*", &devPtr) ; IMMDeviceEnumerator::GetDefaultAudioEndpoint (render, multimedia)
    dev := ComValue(13, devPtr)

    mgr := Voicemix_GetSessionManager(dev)

    enumPtr := 0
    ComCall(5, mgr, "ptr*", &enumPtr) ; IAudioSessionManager2::GetSessionEnumerator
    enum := ComValue(13, enumPtr)

    count := 0
    ComCall(3, enum, "int*", &count) ; IAudioSessionEnumerator::GetCount

    Loop count {
        try {
            idx := A_Index - 1
            ctrlPtr := 0
            ComCall(4, enum, "int", idx, "ptr*", &ctrlPtr) ; IAudioSessionEnumerator::GetSession
            ctrl := ComValue(13, ctrlPtr)

            ctrl2 := ComObjQuery(ctrl, "{BFB7FF88-7239-4FC9-8FA2-07C950BE9C6D}")
            pid := 0
            ComCall(14, ctrl2, "uint*", &pid) ; IAudioSessionControl2::GetProcessId

            sav := ComObjQuery(ctrl, "{87CE5498-68D6-44E5-9215-6DA47EF883D8}")
            sessions.Push(Voicemix_AudioSession(pid, sav))
        } catch {
            continue
        }
    }
    return sessions
}

Voicemix_GetSessionManager(dev) {
    static iidMgr2 := GUID("{77AA99A0-1BD6-484F-8BC7-2C654C9A9B6F}")
    static iidMgr1 := GUID("{BFA971F1-4D5E-40BB-935E-967039BFBEE4}")
    try {
        p := 0
        ComCall(3, dev, "ptr", iidMgr2.Ptr, "uint", 23, "ptr", 0, "ptr*", &p) ; IMMDevice::Activate (IAudioSessionManager2)
        return ComValue(13, p)
    } catch {
        p := 0
        ComCall(3, dev, "ptr", iidMgr1.Ptr, "uint", 23, "ptr", 0, "ptr*", &p) ; IMMDevice::Activate (IAudioSessionManager)
        return ComValue(13, p)
    }
}

class Voicemix_AudioSession {
    __New(pid, savComObj) {
        this.PID := pid
        this._sav := savComObj
    }
    GetVolume() {
        vol := 0.0
        ComCall(4, this._sav, "float*", &vol) ; ISimpleAudioVolume::GetMasterVolume
        return vol
    }
    SetVolume(v) {
        ComCall(3, this._sav, "float", v, "ptr", 0) ; ISimpleAudioVolume::SetMasterVolume
    }
}

; =====================================================================
; OLED SLEEPER (merged)
; =====================================================================

OLED_Init() {
    global _OLED, OLED_TOKEN, AW_OVERLAY_DEVICE
    global OLED_START_BLACKED, OLED_BLACKOUT_ALPHA
    global OLED_POLL_BLACK_MS

    disp := FindDisplayByMonitorToken(OLED_TOKEN)
    if (disp = "") {
        ShowOSD("OLED token not found — watchdog active", 1200)
        SetTimer(OLED_Watchdog_Tick, OLED_WATCHDOG_MS)
        return
    }

    _OLED["Disp"] := disp
    _OLED["Rect"] := GetMonitorRectByDevice(disp, false)
    _OLED["LastActive"] := A_TickCount

    AW_OVERLAY_DEVICE := disp

    _OLED["Gui"] := OLED_CreateBlackoutGui()
    HideOverlayFromTaskbar(_OLED["Gui"].Hwnd)

    OLED_InitPowerWatcher()

    ; Start blacked out: immediately show the full blackout overlay and set
    ; LastActive far in the past so the tick loop stays in stage 2. Moving
    ; the mouse onto the OLED will wake it normally.
    if (OLED_START_BLACKED) {
        OLED_ShowStage(2)
        _OLED["Stage"] := 2
        _OLED["On"] := true
        _OLED["LastActive"] := 0

        SetTimer(OLED_Tick, OLED_POLL_BLACK_MS)
        _OLED_TimerPeriod := OLED_POLL_BLACK_MS
    } else {
        SetTimer(OLED_Tick, OLED_POLL_IDLE_MS)
        _OLED_TimerPeriod := OLED_POLL_IDLE_MS
    }

    ; Place an invisible 1px window on the OLED taskbar to defeat shyness
    if (OLED_TASKBAR_SHYNESS)
        OLED_Shyness_Create(disp)
}

OLED_Tick(*) {
    global _OLED_TimerPeriod
    global _OLED, OLED_DIM_MS, OLED_BLACK_DELAY_MS, OLED_NEAR_WINDOW_MS
    global OLED_POLL_IDLE_MS, OLED_POLL_ACTIVE_MS, OLED_POLL_BLACK_MS
    global _SS_Active

    if (_SS_Active)
        return

    rect := _OLED["Rect"]
    if !IsObject(rect) {
        OLED_RequestRefresh("NoRect")
        return
    }

    now := A_TickCount
    MouseGetPos(&mx, &my)

    activity := (mx >= rect.L && mx < rect.R && my >= rect.T && my < rect.B)

    if (!activity && OLED_NEAR_WINDOW_MS > 0) {
        dt := now - _OLED["LastActive"]
        if (dt >= (OLED_DIM_MS - OLED_NEAR_WINDOW_MS)) {
            activeWin := WinActive("A")
            if (activeWin) {
                try {
                    WinGetPos(&wx, &wy, &ww, &wh, activeWin)
                    cx := wx + (ww // 2), cy := wy + (wh // 2)
                    if (cx >= rect.L && cx < rect.R && cy >= rect.T && cy < rect.B)
                        activity := true
                }
            }
        }
    }

    prevStage := _OLED["Stage"]

    if (activity) {
        _OLED["LastActive"] := now

        if (_OLED["Stage"] != 0) {
            try _OLED["Gui"].Hide()
            _OLED["On"] := false
            _OLED["Stage"] := 0
        }
    } else {
        dt := now - _OLED["LastActive"]

        if (dt >= (OLED_DIM_MS + OLED_BLACK_DELAY_MS)) {
            if (_OLED["Stage"] != 2) {
                OLED_ShowStage(2)
                _OLED["Stage"] := 2
                _OLED["On"] := true
            }
        } else if (dt >= OLED_DIM_MS) {
            if (_OLED["Stage"] != 1) {
                OLED_ShowStage(1)
                _OLED["Stage"] := 1
                _OLED["On"] := true
            }
        } else {
            if (_OLED["Stage"] != 0) {
                try _OLED["Gui"].Hide()
                _OLED["On"] := false
                _OLED["Stage"] := 0
            }
        }
    }

    ; Recreate the shyness window on any stage transition — the shell can
    ; lose track of it after overlay show/hide or DWM recomposition.
    if (_OLED["Stage"] != prevStage)
        OLED_Shyness_Refresh()

    newPeriod := (_OLED["Stage"] = 0) ? OLED_POLL_IDLE_MS
               : (_OLED["Stage"] = 2) ? OLED_POLL_BLACK_MS
               : OLED_POLL_ACTIVE_MS
    if (newPeriod != _OLED_TimerPeriod) {
        _OLED_TimerPeriod := newPeriod
        SetTimer(OLED_Tick, newPeriod)
    }
}

OLED_ShowStage(stage) {
    global _OLED, OLED_DIM_ALPHA, OLED_BLACKOUT_ALPHA

    alpha := (stage = 1) ? OLED_DIM_ALPHA : OLED_BLACKOUT_ALPHA
    OLED_ShowAlpha(alpha)
}

OLED_ShowAlpha(alpha) {
    global _OLED

    OLED_EnsureGuiAlive()
    rect := _OLED["Rect"]
    if !IsObject(rect)
        return

    x := rect.L, y := rect.T, w := rect.R - rect.L, h := rect.B - rect.T
    if (w < 1 || h < 1)
        return

    _OLED["Gui"].Show("x" x " y" y " w" w " h" h " NoActivate")
    WinSetTransparent(alpha, _OLED["Gui"].Hwnd)
    Dim_ForceTopmost(_OLED["Gui"].Hwnd)
}

OLED_EnsureGuiAlive() {
    global _OLED
    try hwnd := _OLED["Gui"].Hwnd
    catch
        hwnd := 0

    if (!hwnd || !WinExist("ahk_id " hwnd)) {
        try _OLED["Gui"].Destroy()
        _OLED["Gui"] := OLED_CreateBlackoutGui()
        HideOverlayFromTaskbar(_OLED["Gui"].Hwnd)
    }
}

OLED_CreateBlackoutGui() {
    global OLED_CLICKTHROUGH
    opts := "+AlwaysOnTop -Caption +ToolWindow -DPIScale"
    if (OLED_CLICKTHROUGH)
        opts .= " +E0x20"

    g := Gui(opts)
    g.BackColor := "000000"
    return g
}

OLED_TopoChanged() {
    global _OLED
    if (!OLED_ENABLE)
        return

    if (_OLED["TopoPending"])
        return

    _OLED["TopoPending"] := true
    SetTimer(() => (
        _OLED["TopoPending"] := false,
        OLED_RefreshAndReapply("WM_DISPLAYCHANGE")
    ), -500)
}

OLED_RequestRefresh(reason := "") {
    global _OLED
    if (!OLED_ENABLE)
        return

    if (_OLED["RefreshPending"])
        return

    _OLED["RefreshPending"] := true
    SetTimer(() => (
        _OLED["RefreshPending"] := false,
        OLED_RefreshAndReapply(reason)
    ), -800)
}

OLED_RefreshAndReapply(reason := "") {
    global _OLED, OLED_TOKEN, AW_OVERLAY_DEVICE
    global OLED_TASKBAR_SHYNESS, OLED_WATCHDOG_MS

    disp := FindDisplayByMonitorToken(OLED_TOKEN)
    if (disp = "") {
        ; Display lost — clean up and hand off to the watchdog
        if (_OLED["Disp"] != "") {
            OLED_HideNow()
            SetTimer(OLED_Tick, 0)
            _OLED["Disp"] := ""
            _OLED["Rect"] := 0
            _OLED_DestroyShyness()
        }
        SetTimer(OLED_Watchdog_Tick, OLED_WATCHDOG_MS)
        return
    }

    _OLED["Disp"] := disp
    _OLED["Rect"] := GetMonitorRectByDevice(disp, false)

    AW_OVERLAY_DEVICE := disp

    if (_OLED["Stage"] = 1)
        OLED_ShowAlpha(OLED_DIM_ALPHA)
    else if (_OLED["Stage"] = 2)
        OLED_ShowAlpha(OLED_BLACKOUT_ALPHA)

    ; Reposition the shyness window in case the OLED moved
    if (OLED_TASKBAR_SHYNESS)
        OLED_Shyness_Reposition(disp)
}

; ---- Taskbar shyness defeat ----
; Places a small opaque black window at the top of the OLED monitor so
; StartAllBack's dynamic shyness sees a "window" and stays hidden.
; Owned by the script's main window to suppress the taskbar button.

; Destroy the shyness window. Used everywhere instead of inline destroy blocks.
_OLED_DestroyShyness() {
    global _OLED_ShynessGui
    if (_OLED_ShynessGui) {
        try _OLED_ShynessGui.Destroy()
        _OLED_ShynessGui := 0
    }
}

OLED_Shyness_Create(disp) {
    global _OLED_ShynessGui

    rect := GetMonitorRectByDevice(disp, false)
    if !IsObject(rect)
        return

    g := Gui("-Caption -DPIScale")
    g.BackColor := "000000"
    g.Show(Format("x{1} y{2} w1 h1 NA", rect.L, rect.T + ((rect.B - rect.T) // 2)))

    DllCall("user32\SetWindowLongPtrW", "ptr", g.Hwnd, "int", -8, "ptr", A_ScriptHwnd, "ptr")

    _OLED_ShynessGui := g
}

OLED_Shyness_Reposition(disp) {
    global _OLED_ShynessGui

    if (!_OLED_ShynessGui)
        return

    rect := GetMonitorRectByDevice(disp, false)
    if !IsObject(rect)
        return

    try WinMove(rect.L, rect.T + ((rect.B - rect.T) // 2), 1, 1, _OLED_ShynessGui.Hwnd)
}

; Destroy and recreate the shyness window. The shell can lose track of it
; after OLED overlay show/hide cycles or DWM recomposition events.
OLED_Shyness_Refresh() {
    global _OLED, OLED_TASKBAR_SHYNESS

    if (!OLED_TASKBAR_SHYNESS)
        return

    _OLED_DestroyShyness()

    disp := _OLED["Disp"]
    if (disp != "")
        OLED_Shyness_Create(disp)
}

; Fired by Explorer's TaskbarCreated broadcast. Shell extensions (StartAllBack)
; are live at this point, so recreating the shyness window guarantees it gets
; tracked. Also runs on Explorer restart, giving free crash-recovery.
_OLED_OnTaskbarCreated(*) {
    global OLED_TASKBAR_SHYNESS
    if (OLED_TASKBAR_SHYNESS)
        OLED_Shyness_Refresh()
}

OLED_PauseWhileScreensaver(isPaused) {
    global OLED_ENABLE, _OLED
    if (!OLED_ENABLE)
        return
    if (isPaused) {
        OLED_HideNow()
    } else {
        ; Resume with OLED blacked out — the user is at a secondary display,
        ; so keep the OLED dark until the mouse moves onto it. Same logic as
        ; OLED_START_BLACKED: show stage 2 and set LastActive far in the past.
        OLED_ShowStage(2)
        _OLED["Stage"] := 2
        _OLED["On"] := true
        _OLED["LastActive"] := 0
        ; Refresh shyness window after screensaver exits
        OLED_Shyness_Refresh()
    }
}

OLED_HideNow() {
    global _OLED
    if (_OLED["Stage"] != 0) {
        try _OLED["Gui"].Hide()
        _OLED["On"] := false
        _OLED["Stage"] := 0
    }
}

; ---- OLED Watchdog ----
; Activated when the OLED display is missing (startup failure or mid-session
; loss via OLED_RefreshAndReapply). Polls until the display reappears, does
; a full reinit into blacked-out state, then stops itself.

OLED_Watchdog_Tick(*) {
    global _OLED, _OLED_TimerPeriod, OLED_TOKEN, AW_OVERLAY_DEVICE
    global OLED_POLL_BLACK_MS, OLED_TASKBAR_SHYNESS

    disp := FindDisplayByMonitorToken(OLED_TOKEN)

    if (disp = "") {
        ; Display not found — if it was previously tracked, clean up
        if (_OLED["Disp"] != "") {
            OLED_HideNow()
            SetTimer(OLED_Tick, 0)
            _OLED["Disp"] := ""
            _OLED["Rect"] := 0
            _OLED_DestroyShyness()
        }
        return
    }

    ; Display found and matches current — nothing to do
    if (disp = _OLED["Disp"]) {
        SetTimer(OLED_Watchdog_Tick, 0)
        return
    }

    ; Display appeared (was "" or changed path) — full reinit
    _OLED["Disp"] := disp
    _OLED["Rect"] := GetMonitorRectByDevice(disp, false)
    AW_OVERLAY_DEVICE := disp

    OLED_EnsureGuiAlive()
    OLED_InitPowerWatcher()

    ; Start blacked out — same as OLED_START_BLACKED and screensaver exit
    OLED_ShowStage(2)
    _OLED["Stage"] := 2
    _OLED["On"] := true
    _OLED["LastActive"] := 0

    SetTimer(OLED_Tick, OLED_POLL_BLACK_MS)
    _OLED_TimerPeriod := OLED_POLL_BLACK_MS

    ; Recreate shyness window at the (possibly new) display position
    if (OLED_TASKBAR_SHYNESS) {
        _OLED_DestroyShyness()
        OLED_Shyness_Create(disp)
    }

    ; Display recovered — stop polling
    SetTimer(OLED_Watchdog_Tick, 0)
}

OLED_InitPowerWatcher() {
    global _OLED_PowerNotify, GUID_CONSOLE_DISPLAY_STATE, _OLED_ConsoleGuidBuf

    if (_OLED_PowerNotify)
        return

    _OLED_ConsoleGuidBuf := Buffer(16, 0)
    DllCall("Ole32\CLSIDFromString", "WStr", GUID_CONSOLE_DISPLAY_STATE, "Ptr", _OLED_ConsoleGuidBuf)

    _OLED_PowerNotify := DllCall("User32\RegisterPowerSettingNotification"
        , "Ptr", A_ScriptHwnd
        , "Ptr", _OLED_ConsoleGuidBuf.Ptr
        , "UInt", 0
        , "Ptr")

    OnMessage(0x0218, OLED_WM_POWERBROADCAST)
}

OLED_WM_POWERBROADCAST(wParam, lParam, msg, hwnd) {
    if (wParam != 0x8013) ; PBT_POWERSETTINGCHANGE
        return

    len := NumGet(lParam + 16, 0, "UInt")
    if (len < 1)
        return

    guid := Buffer(16, 0)
    DllCall("RtlMoveMemory", "Ptr", guid.Ptr, "Ptr", lParam, "UPtr", 16)

    if !OLED_IsConsoleDisplayStateGuid(guid)
        return

    data := NumGet(lParam + 20, 0, "UChar")
    if (data = 1) ; ON
        OLED_RequestRefresh("DisplayOn")
}

; FIX #9: Replace 16-iteration byte loop with a single memcmp DllCall
OLED_IsConsoleDisplayStateGuid(guidBuf) {
    static ref := 0
    if !ref {
        ref := Buffer(16, 0)
        DllCall("Ole32\CLSIDFromString", "WStr", "{6FE69556-704A-47A0-8F24-C28D936FDA47}", "Ptr", ref)
    }
    return DllCall("msvcrt\memcmp", "ptr", guidBuf.Ptr, "ptr", ref.Ptr, "uptr", 16, "int") = 0
}

; =====================================================================
; SHARED HELPERS (monitor rect cache, device token resolver, etc.)
; =====================================================================

; FIX #6: Singleton MMDeviceEnumerator — avoids re-instantiating this COM
; object in every audio-related function. All callers share one instance.
GetMMDeviceEnumerator() {
    static devEnum := 0
    if (!devEnum)
        devEnum := ComObject("{BCDE0395-E52F-467C-8E3D-C4579291692E}", "{A95664D2-9614-4F35-A746-DE8DB63617E6}")
    return devEnum
}

GetMonitorRectByDevice(deviceName, workArea := true) {
    global _MonRectCache
    static MONITORINFOEXW_SIZE := 40 + 32*2  ; 104 bytes

    key := deviceName "|" (workArea ? "1" : "0")
    if (_MonRectCache.Has(key))
        return _MonRectCache[key]

    static monitors := []
    static cb := CallbackCreate((hMon, hdc, lprc, dwData) => (monitors.Push(hMon), true), "Fast")
    monitors.Length := 0
    ok := DllCall("user32\EnumDisplayMonitors", "ptr", 0, "ptr", 0, "ptr", cb, "ptr", 0, "int")
    if (!ok)
        return 0

    buf := Buffer(MONITORINFOEXW_SIZE, 0)
    for hMon in monitors {
        DllCall("RtlZeroMemory", "ptr", buf.Ptr, "uptr", MONITORINFOEXW_SIZE)
        NumPut("uint", MONITORINFOEXW_SIZE, buf, 0)

        if !DllCall("user32\GetMonitorInfoW", "ptr", hMon, "ptr", buf, "int")
            continue

        dev := StrGet(buf.Ptr + 40, 32, "UTF-16")
        if (dev != deviceName)
            continue

        off := workArea ? 20 : 4
        rect := { L: NumGet(buf, off + 0, "int")
                , T: NumGet(buf, off + 4, "int")
                , R: NumGet(buf, off + 8, "int")
                , B: NumGet(buf, off + 12, "int") }

        _MonRectCache[key] := rect
        return rect
    }
    return 0
}

Dim_GetOverlayRect(cfg) {
    dev := ""
    if (cfg.HasProp("overlayDevice") && cfg.overlayDevice)
        dev := cfg.overlayDevice
    else if (cfg.HasProp("ddcTarget") && cfg.ddcTarget) {
        if RegExMatch(cfg.ddcTarget, "i)^(\\\\\.\\DISPLAY\d+)", &m)
            dev := m[1]
    }

    if (dev != "") {
        rect := GetMonitorRectByDevice(dev, cfg.useWorkArea)
        if IsObject(rect)
            return rect
    }
    return 0
}

Dim_ForceTopmost(hwnd) {
    static HWND_TOPMOST := -1
    static SWP_NOMOVE := 0x0002, SWP_NOSIZE := 0x0001, SWP_NOACTIVATE := 0x0010
    DllCall("User32\SetWindowPos", "ptr", hwnd, "ptr", HWND_TOPMOST
        , "int", 0, "int", 0, "int", 0, "int", 0
        , "uint", SWP_NOMOVE|SWP_NOSIZE|SWP_NOACTIVATE)
}

GetDeviceFriendlyName(dev) {
    static key := MakePROPERTYKEY("{A45C254E-DF1C-4EFD-8020-67D146A850E0}", 14)

    storePtr := 0
    ComCall(4, dev, "uint", 0, "ptr*", &storePtr) ; IMMDevice::OpenPropertyStore
    store := ComValue(13, storePtr)

    pv := Buffer(24, 0)
    ComCall(5, store, "ptr", key.Ptr, "ptr", pv.Ptr) ; IPropertyStore::GetValue

    name := PropVariantToString(pv)
    PropVariantClear(pv)
    return name
}

GUID(str) {
    buf := Buffer(16, 0)
    hr := DllCall("ole32\CLSIDFromString", "wstr", str, "ptr", buf.Ptr, "uint")
    if (hr != 0)
        throw OSError(hr, "CLSIDFromString failed for " str)
    return buf
}

MakePROPERTYKEY(fmtidStr, pid) {
    buf := Buffer(20, 0)
    DllCall("ole32\CLSIDFromString", "wstr", fmtidStr, "ptr", buf.Ptr)
    NumPut("uint", pid, buf, 16)
    return buf
}

PropVariantToString(pv) {
    vt := NumGet(pv, 0, "ushort")
    if (vt = 31 || vt = 8) {
        p := NumGet(pv, 8, "ptr")
        return p ? StrGet(p, "UTF-16") : ""
    }
    return ""
}

PropVariantClear(pv) {
    DllCall("ole32\PropVariantClear", "ptr", pv.Ptr)
}

; --- Token resolver (from OLED Sleeper) ---
FindDisplayByMonitorToken(token) {
    static EDD_GET_DEVICE_INTERFACE_NAME := 0x00000001
    static DDW_SIZE   := 4 + (32*2) + (128*2) + 4 + (128*2) + (128*2)
    static OFF_NAME   := 4
    static OFF_STRING := OFF_NAME + (32*2)
    static OFF_FLAGS  := OFF_STRING + (128*2)
    static OFF_ID     := OFF_FLAGS + 4

    token := Trim(token)
    if (token = "")
        return ""

    i := 0
    loop {
        ; FIX #3: Allocate and zero the full buffer each iteration so stale
        ; DeviceString/DeviceID from the previous pass cannot bleed through
        dev := Buffer(DDW_SIZE, 0)
        NumPut("UInt", DDW_SIZE, dev, 0)

        if !DllCall("User32\EnumDisplayDevicesW", "Ptr", 0, "UInt", i, "Ptr", dev, "UInt", EDD_GET_DEVICE_INTERFACE_NAME)
            break

        dispName := StrGet(dev.Ptr + OFF_NAME,   32,  "UTF-16")
        dStr     := StrGet(dev.Ptr + OFF_STRING,  128, "UTF-16")
        dId      := StrGet(dev.Ptr + OFF_ID,      128, "UTF-16")

        if ((dId != "" && InStr(dId, token)) || (dStr != "" && InStr(dStr, token)))
            return dispName

        j := 0
        loop {
            ; FIX #3 (inner): Same fix for monitor-level buffer
            mon := Buffer(DDW_SIZE, 0)
            NumPut("UInt", DDW_SIZE, mon, 0)

            if !DllCall("User32\EnumDisplayDevicesW", "WStr", dispName, "UInt", j, "Ptr", mon, "UInt", EDD_GET_DEVICE_INTERFACE_NAME)
                break

            mStr := StrGet(mon.Ptr + OFF_STRING, 128, "UTF-16")
            mId  := StrGet(mon.Ptr + OFF_ID,     128, "UTF-16")
            if ((mId != "" && InStr(mId, token)) || (mStr != "" && InStr(mStr, token)))
                return dispName

            j++
        }

        i++
    }
    return ""
}

HideOverlayFromTaskbar(hwnd) {
    static GWL_EXSTYLE := -20
    static GWLP_HWNDPARENT := -8
    static WS_EX_TOOLWINDOW := 0x00000080
    static WS_EX_APPWINDOW  := 0x00040000
    static SWP_NOMOVE := 0x0002, SWP_NOSIZE := 0x0001, SWP_NOZORDER := 0x0004
    static SWP_NOACTIVATE := 0x0010, SWP_FRAMECHANGED := 0x0020

    if !hwnd
        return

    DllCall("user32\SetWindowLongPtrW", "ptr", hwnd, "int", GWLP_HWNDPARENT, "ptr", A_ScriptHwnd, "ptr")

    ex := DllCall("user32\GetWindowLongPtrW", "ptr", hwnd, "int", GWL_EXSTYLE, "ptr")
    ex := (ex | WS_EX_TOOLWINDOW) & ~WS_EX_APPWINDOW
    DllCall("user32\SetWindowLongPtrW", "ptr", hwnd, "int", GWL_EXSTYLE, "ptr", ex, "ptr")

    DllCall("user32\SetWindowPos", "ptr", hwnd, "ptr", 0, "int", 0, "int", 0, "int", 0, "int", 0
        , "uint", SWP_NOMOVE|SWP_NOSIZE|SWP_NOZORDER|SWP_NOACTIVATE|SWP_FRAMECHANGED)
}

; =====================================================================
; HOME ASSISTANT INTEGRATION
; =====================================================================
CallHA(entity_id, domain, service, feedback := false) {
    global HA_URL, HA_TOKEN
    url := HA_URL "/api/services/" domain "/" service
    body := '{"entity_id": "' entity_id '"}'

    try {
        req := ComObject("WinHttp.WinHttpRequest.5.1")
        req.SetTimeouts(2000, 2000, 3000, 5000)
        req.Open("POST", url, true)   ; true = async — Send() returns immediately
        req.SetRequestHeader("Authorization", HA_TOKEN)
        req.SetRequestHeader("Content-Type", "application/json")
        req.Send(body)

        if (feedback) {
            ShowOSD("🚪 Opening…")
            ; Poll for the response after 3s — the COM object stays alive via the
            ; Bind closure until the timer fires, so the request completes in the
            ; background without blocking hotkeys, timers, or the OLED sleeper.
            SetTimer(HA_CheckResult.Bind(req), -3000)
        } else {
            ShowOSD("HA: " entity_id " " service)
            ; Park a reference so AHK doesn't release the COM object (and abort
            ; the in-flight request) when this function returns. The no-op timer
            ; fires after 5s, the Bind closure drops, and the object is freed.
            SetTimer(((_r, *) => 0).Bind(req), -5000)
        }
    } catch {
        ShowOSD("HA Request Failed")
    }
}

HA_CheckResult(req, *) {
    try {
        ; WaitForResponse(0) — check instantly, don't block
        if (req.WaitForResponse(0)) {
            if (req.Status = 200)
                ShowOSD("🚪 Door ✓", 1200)
            else
                ShowOSD("🚪 Failed (" req.Status ")", 1500)
        } else {
            ShowOSD("🚪 Timed out", 1500)
        }
    } catch {
        ShowOSD("🚪 No response", 1500)
    }
}

; =====================================================================
; CLEANUP
; =====================================================================

App_Cleanup(ExitReason, ExitCode) {
    global _OLED_PowerNotify, _OLED
    global DIM_UP, DIM_DOWN
    global _AW_OverlayGui
    global _SS_AW_Gui

    ; Restore system cursors and mic state
    try Cursor_Show()
    try SS_MicMute_Exit()
    try SS_Volume_Exit()

    if (_OLED_PowerNotify) {
        try DllCall("User32\UnregisterPowerSettingNotification", "Ptr", _OLED_PowerNotify)
        _OLED_PowerNotify := 0
    }

    try {
        if (IsObject(_OLED["Gui"])) {
            try _OLED["Gui"].Hide()
            try _OLED["Gui"].Destroy()
        }
    }
    try _OLED_DestroyShyness()

    for cfg in [DIM_UP, DIM_DOWN] {
        try {
            if (cfg._gui) {
                cfg._gui.Destroy()
                cfg._gui := 0
            }
        }
    }
    try {
        if (_AW_OverlayGui) {
            _AW_OverlayGui.Destroy()
            _AW_OverlayGui := 0
        }
    }
    try Screensaver_AW_Hide()
}
