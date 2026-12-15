#pragma once

#include <QRect>
#include <cstdint>
#include <functional>
#include <memory>

namespace waku::livewall {

// The Windows side of the live wallpaper layer (win32/desktop_layer_win.cpp), behind an interface
// so the service is tested without a desktop.
//
// The layer: Windows has no moving-wallpaper concept, so this uses the one seam the shell leaves
// (as github.com/elazarza/wallrotate does): Progman, asked with the undocumented 0x052C message,
// splits the desktop into a wallpaper painter (a WorkerW) and the icon host (SHELLDLL_DefView). A
// window parented into that WorkerW draws above the wallpaper and below the desktop icons. Of the
// WorkerW windows alive only one paints; the others are hidden leftovers that take child windows
// which never draw, so a parent must be visible and span the whole virtual screen. Progman itself
// is no parent: the icon host spans the desktop above anything parented there.
class DesktopLayer {
 public:
  virtual ~DesktopLayer() = default;

  // Parents a top-level window (its native handle) into the painting WorkerW over the monitor
  // `monitor` (an HMONITOR) and shows it there, in the monitor's full bounds. False when no usable
  // WorkerW was found.
  virtual bool attach(std::uintptr_t window, std::uintptr_t monitor) = 0;
  // Gives the window back to the desktop (top level again, hidden).
  virtual void detach(std::uintptr_t window) = 0;
  // The WorkerW a window is in still exists (Explorer restarting destroys it with its children's
  // placement); false asks for attach() again.
  virtual bool attached(std::uintptr_t window) const = 0;

  // The monitor (HMONITOR) a window is on, the nearest one when it straddles.
  virtual std::uintptr_t monitorOf(std::uintptr_t window) const = 0;
  // A window (not the shell's own, not cloaked or minimised) spans the monitor's work area.
  virtual bool covered(std::uintptr_t monitor) const = 0;
  // A fullscreen Direct3D app, presentation mode or "busy" (SHQueryUserNotificationState).
  virtual bool busy() const = 0;
};

std::unique_ptr<DesktopLayer> makeWin32DesktopLayer();

// Session and power events: the screen locks and unlocks, the display goes off and on, the PC
// goes to battery and back, and Explorer restarts (the "TaskbarCreated" broadcast). Callbacks run
// on the thread that made the watcher (the GUI thread). Win32: a hidden window registered for
// WTS session notifications and power setting notifications.
struct SystemEventCallbacks {
  std::function<void(bool)> locked;
  std::function<void(bool)> displayOff;
  std::function<void(bool)> onBattery;
  std::function<void()> explorerRestarted;
};

class SystemEvents {
 public:
  virtual ~SystemEvents() = default;
  virtual bool locked() const = 0;
  virtual bool displayOff() const = 0;
  virtual bool onBattery() const = 0;
};

std::unique_ptr<SystemEvents> makeWin32SystemEvents(SystemEventCallbacks callbacks);

}  // namespace waku::livewall
