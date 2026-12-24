# window_frames

The borders and title bars of other programs' windows in the shell's colours (`WindowFrames` in
`waku.services`). Nerdium uses it to carry the theme to app windows (Appearance > App Windows).

## Types

| QML name | Class | Notes |
|---|---|---|
| `WindowFrames` | `WindowFrames` | `enabled`, `activeBorder` (the window in front), `border` (the others), `caption`, `captionText`. A colour that is not set stays Windows' own |

`FramePainter` is the seam: `win32/frame_painter_win.cpp` is the real one,
`testing/fake_frame_painter.h` the fake. Without a live desktop there is none and nothing happens.

## How it works

Everything runs on the GUI thread. Enabling paints every open window with a frame once, then two
out-of-context WinEvent hooks keep up: `EVENT_OBJECT_SHOW` paints a window that appears,
`EVENT_SYSTEM_FOREGROUND` moves the active colour. Property changes are gathered for one event loop
turn, so a theme change is one pass. There is no timer.

A window has a frame when it is a visible top-level window of another process with a caption or a
sizing border, and not `WS_EX_NOACTIVATE`.

## Windows APIs

All documented: `DwmSetWindowAttribute` with `DWMWA_BORDER_COLOR`, `DWMWA_CAPTION_COLOR` and
`DWMWA_TEXT_COLOR` (Windows 11, build 22000), which works on windows of other processes of the same
integrity level, `EnumWindows` and `SetWinEventHook`. Nothing is injected.

## Limits

- Programs that draw their own title bar (browsers, most Electron apps, File Explorer's tabs) show
  only the border.
- Windows of programs running as administrator refuse the colours of a normal process.
- The attributes cannot be read back, so switching off sets Windows' default, also where the program
  had set a colour itself; the program's own colour returns when it sets it again.
- After a crash the colours stay until the shell runs again (the supervisor starts it) or the window
  closes.
