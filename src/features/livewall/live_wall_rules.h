#pragma once

#include <QRect>
#include <QSizeF>
#include <QString>

namespace waku::livewall {

// The rules of the live wallpaper layer that do not touch Windows (ported from
// github.com/elazarza/wallrotate), kept apart so the tests can pin them down.

// What a wallpaper file is: "gif" (an animated image), "video" (mp4, m4v, mov, wmv, avi, mkv,
// webm: what Media Foundation opens out of the box), "image" (a still: jpg, jpeg, png, bmp, webp),
// or "" for anything else. By extension, case ignored.
QString mediaKind(const QString& path);

// A window covers a screen when it spans the screen's work area (not its full bounds: a maximised
// window stops at the taskbar's edge, and the strip behind a bar is no visible wallpaper anyway).
bool coversArea(const QRect& window, const QRect& workArea);

// Why a live wallpaper should not draw right now. Anything true pauses it: nobody can see it, so
// nothing is decoded or drawn.
struct PauseInputs {
  bool locked = false;          // the session is locked (WTS_SESSION_LOCK)
  bool displayOff = false;      // the console display is off or dimmed to off
  bool onBattery = false;       // running on battery power
  bool pauseOnBattery = false;  // the user's choice: stop on battery
  bool busy =
      false;  // a fullscreen D3D app, presentation mode or "busy" (SHQueryUserNotificationState)
  bool covered = false;          // a window spans this screen's work area
  bool pauseWhenCovered = true;  // the user's choice (WallRotate's pause_when_covered)
};
bool shouldPause(const PauseInputs& in);

// The part of a `source` picture to draw so it fills `target` without distortion, cropping the
// overflow evenly on both sides (CSS object-fit: cover), in source pixels.
QRectF coverSourceRect(const QSizeF& source, const QSizeF& target);

}  // namespace waku::livewall
