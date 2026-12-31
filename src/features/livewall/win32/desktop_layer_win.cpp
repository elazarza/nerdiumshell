#include "features/livewall/desktop_layer.h"

// windows.h first.
#include <windows.h>
#include <dwmapi.h>
#include <shellapi.h>
#include <wtsapi32.h>

#include <QDebug>
#include <algorithm>
#include <map>
#include <vector>

#include "features/livewall/live_wall_rules.h"

namespace waku::livewall {
namespace {

HWND toHwnd(std::uintptr_t value) { return reinterpret_cast<HWND>(value); }

QRect toQRect(const RECT& r) {
  return QRect(QPoint(r.left, r.top), QPoint(r.right - 1, r.bottom - 1));
}

// A parent is only useful if it is on screen and covers every monitor.
bool usableParent(HWND hwnd) {
  if (!hwnd || !IsWindowVisible(hwnd)) return false;
  RECT r{};
  if (!GetWindowRect(hwnd, &r)) return false;
  const int vx = GetSystemMetrics(SM_XVIRTUALSCREEN);
  const int vy = GetSystemMetrics(SM_YVIRTUALSCREEN);
  const int vw = GetSystemMetrics(SM_CXVIRTUALSCREEN);
  const int vh = GetSystemMetrics(SM_CYVIRTUALSCREEN);
  return r.left <= vx && r.top <= vy && r.right >= vx + vw && r.bottom >= vy + vh;
}

BOOL CALLBACK findWorkerAfterDefView(HWND hwnd, LPARAM param) {
  auto* out = reinterpret_cast<HWND*>(param);
  if (FindWindowExW(hwnd, nullptr, L"SHELLDLL_DefView", nullptr)) {
    if (HWND worker = FindWindowExW(nullptr, hwnd, L"WorkerW", nullptr)) {
      *out = worker;
      return FALSE;
    }
  }
  return TRUE;
}

// Every WorkerW that could be the wallpaper painter, best first, only the usable ones: the
// top-level WorkerW right after the window hosting SHELLDLL_DefView, then every other top-level
// WorkerW, then (Windows 11 keeps the painter as a child of Progman) every WorkerW child of
// Progman.
std::vector<HWND> collectWorkers() {
  std::vector<HWND> out;
  HWND progman = FindWindowW(L"Progman", nullptr);
  if (!progman) return out;
  HWND preferred = nullptr;
  EnumWindows(findWorkerAfterDefView, reinterpret_cast<LPARAM>(&preferred));
  if (preferred) out.push_back(preferred);
  for (HWND h = FindWindowExW(nullptr, nullptr, L"WorkerW", nullptr); h;
       h = FindWindowExW(nullptr, h, L"WorkerW", nullptr)) {
    if (std::find(out.begin(), out.end(), h) == out.end()) out.push_back(h);
  }
  for (HWND h = FindWindowExW(progman, nullptr, L"WorkerW", nullptr); h;
       h = FindWindowExW(progman, h, L"WorkerW", nullptr)) {
    if (std::find(out.begin(), out.end(), h) == out.end()) out.push_back(h);
  }
  out.erase(std::remove_if(out.begin(), out.end(), [](HWND h) { return !usableParent(h); }),
            out.end());
  return out;
}

// The painting WorkerW. With none, Progman is asked to split the desktop (0x052C, the same
// three forms WallRotate sends), which creates one; it is not asked otherwise, as asking also
// retires the WorkerW a window may already be in.
HWND desktopParent() {
  std::vector<HWND> workers = collectWorkers();
  if (workers.empty()) {
    if (HWND progman = FindWindowW(L"Progman", nullptr)) {
      DWORD_PTR result = 0;
      for (const auto& [wp, lp] : {std::pair<WPARAM, LPARAM>{0, 0}, {0x0D, 0x01}, {0x0D, 0x00}}) {
        SendMessageTimeoutW(progman, 0x052C, wp, lp, SMTO_NORMAL, 1000, &result);
      }
    }
    workers = collectWorkers();
  }
  return workers.empty() ? nullptr : workers.front();
}

// Windows 11 24H2 and later: Progman holds the icon host (SHELLDLL_DefView, a layered child drawn
// with transparency over its siblings) and, below it, the wallpaper painter when there is one.
// Returns that icon host, or null in the older arrangement.
HWND layeredIconHost(HWND progman) {
  if (!progman || !usableParent(progman)) return nullptr;
  HWND view = FindWindowExW(progman, nullptr, L"SHELLDLL_DefView", nullptr);
  if (!view || !(GetWindowLongPtrW(view, GWL_EXSTYLE) & WS_EX_LAYERED)) return nullptr;
  return view;
}

// The shell's own windows span the whole desktop; counting them as covering gets it backwards
// (clicking the desktop would pause every screen).
bool isDesktopWindow(HWND hwnd) {
  wchar_t name[64] = {};
  if (GetClassNameW(hwnd, name, 64) <= 0) return false;
  for (const wchar_t* shell : {L"Progman", L"WorkerW", L"SHELLDLL_DefView", L"SysListView32",
                               L"Shell_TrayWnd", L"Shell_SecondaryTrayWnd"}) {
    if (wcscmp(name, shell) == 0) return true;
  }
  return false;
}

// Overlays drawn over everything that never take focus or let input through, such as the
// full-screen transparent window the NVIDIA app's in-game overlay keeps open at all times. They
// hide nothing; counting them as covering paused the live wallpaper for good.
bool isOverlayWindow(HWND hwnd) {
  const LONG_PTR ex = GetWindowLongPtrW(hwnd, GWL_EXSTYLE);
  if (ex & WS_EX_TRANSPARENT) return true;
  return (ex & WS_EX_LAYERED) && (ex & WS_EX_NOACTIVATE);
}

struct CoverScan {
  QRect area;
  DWORD ownPid = 0;
  bool covered = false;
};

BOOL CALLBACK scanCover(HWND hwnd, LPARAM param) {
  auto& scan = *reinterpret_cast<CoverScan*>(param);
  if (!IsWindowVisible(hwnd) || IsIconic(hwnd) || isDesktopWindow(hwnd) || isOverlayWindow(hwnd))
    return TRUE;
  DWORD pid = 0;
  GetWindowThreadProcessId(hwnd, &pid);
  if (pid == scan.ownPid) return TRUE;  // the bar's own panels and popups never hide the desktop
  // UWP keeps suspended apps around as visible but cloaked full-screen windows.
  DWORD cloaked = 0;
  if (SUCCEEDED(DwmGetWindowAttribute(hwnd, DWMWA_CLOAKED, &cloaked, sizeof(cloaked))) && cloaked)
    return TRUE;
  RECT r{};
  if (!GetWindowRect(hwnd, &r)) return TRUE;
  if (coversArea(toQRect(r), scan.area)) {
    scan.covered = true;
    return FALSE;
  }
  return TRUE;
}

class Win32DesktopLayer final : public DesktopLayer {
 public:
  bool attach(std::uintptr_t window, std::uintptr_t monitor) override {
    HWND child = toHwnd(window);
    if (!IsWindow(child)) return false;
    MONITORINFO info{};
    info.cbSize = sizeof(info);
    if (!GetMonitorInfoW(reinterpret_cast<HMONITOR>(monitor), &info)) return false;
    // Where Progman holds the icon host itself, the window goes right below that: above the
    // wallpaper painter, which Explorer creates, hides and destroys as it likes (it took a window
    // parented into it along), and in the same place when there is no painter at all.
    HWND progman = FindWindowW(L"Progman", nullptr);
    HWND iconHost = layeredIconHost(progman);
    HWND parent = iconHost ? progman : desktopParent();
    if (!parent) {
      qWarning() << "livewall: no usable WorkerW; the live wallpaper cannot be shown";
      return false;
    }
    // A child of the parent, at the monitor's place in its client area.
    LONG_PTR style = GetWindowLongPtrW(child, GWL_STYLE);
    style = (style & ~static_cast<LONG_PTR>(WS_POPUP | WS_CAPTION | WS_THICKFRAME)) | WS_CHILD;
    SetWindowLongPtrW(child, GWL_STYLE, style);
    SetParent(child, parent);
    POINT origin{info.rcMonitor.left, info.rcMonitor.top};
    ScreenToClient(parent, &origin);
    SetWindowPos(child, iconHost ? iconHost : HWND_TOP, origin.x, origin.y,
                 info.rcMonitor.right - info.rcMonitor.left,
                 info.rcMonitor.bottom - info.rcMonitor.top,
                 SWP_NOACTIVATE | SWP_SHOWWINDOW | SWP_FRAMECHANGED);
    parents_[window] = parent;
    return IsWindowVisible(child) != FALSE;
  }

  void detach(std::uintptr_t window) override {
    parents_.erase(window);
    HWND child = toHwnd(window);
    if (!IsWindow(child)) return;
    ShowWindow(child, SW_HIDE);
    SetParent(child, nullptr);
    LONG_PTR style = GetWindowLongPtrW(child, GWL_STYLE);
    SetWindowLongPtrW(child, GWL_STYLE, (style & ~static_cast<LONG_PTR>(WS_CHILD)) | WS_POPUP);
  }

  bool attached(std::uintptr_t window) const override {
    const auto found = parents_.find(window);
    if (found == parents_.end()) return false;
    HWND parent = found->second;
    HWND child = toHwnd(window);
    if (!IsWindow(child) || !IsWindow(parent) || GetParent(child) != parent ||
        !usableParent(parent) || !IsWindowVisible(child)) {
      return false;
    }
    wchar_t name[16] = {};
    GetClassNameW(parent, name, 16);
    if (wcscmp(name, L"Progman") != 0) return true;
    // In Progman: still below the icon host, with no painter (or anything else of Explorer's)
    // put between them, which would cover it. Our own windows for other screens may be there.
    HWND iconHost = layeredIconHost(parent);
    if (!iconHost) return false;
    for (HWND above = GetWindow(child, GW_HWNDPREV); above; above = GetWindow(above, GW_HWNDPREV)) {
      if (above == iconHost) return true;
      if (parents_.count(reinterpret_cast<std::uintptr_t>(above)) == 0 && IsWindowVisible(above))
        return false;
    }
    return false;
  }

  bool exists(std::uintptr_t window) const override { return IsWindow(toHwnd(window)) != FALSE; }

  std::uintptr_t monitorOf(std::uintptr_t window) const override {
    return reinterpret_cast<std::uintptr_t>(
        MonitorFromWindow(toHwnd(window), MONITOR_DEFAULTTONEAREST));
  }

  bool covered(std::uintptr_t monitor) const override {
    MONITORINFO info{};
    info.cbSize = sizeof(info);
    if (!GetMonitorInfoW(reinterpret_cast<HMONITOR>(monitor), &info)) return false;
    CoverScan scan;
    scan.area = toQRect(info.rcWork);
    scan.ownPid = GetCurrentProcessId();
    EnumWindows(scanCover, reinterpret_cast<LPARAM>(&scan));
    return scan.covered;
  }

  bool busy() const override {
    QUERY_USER_NOTIFICATION_STATE state{};
    if (FAILED(SHQueryUserNotificationState(&state))) return false;
    return state == QUNS_RUNNING_D3D_FULL_SCREEN || state == QUNS_PRESENTATION_MODE ||
           state == QUNS_BUSY;
  }

 private:
  std::map<std::uintptr_t, HWND> parents_;
};

// ---- session and power events

constexpr wchar_t kEventsClass[] = L"WakuLiveWallEvents";

class Win32SystemEvents final : public SystemEvents {
 public:
  explicit Win32SystemEvents(SystemEventCallbacks callbacks) : callbacks_(std::move(callbacks)) {
    taskbarCreated_ = RegisterWindowMessageW(L"TaskbarCreated");
    WNDCLASSW wc{};
    wc.lpfnWndProc = &Win32SystemEvents::proc;
    wc.hInstance = GetModuleHandleW(nullptr);
    wc.lpszClassName = kEventsClass;
    RegisterClassW(&wc);  // fails harmlessly when already registered
    // A hidden top-level window (not message-only: broadcasts such as TaskbarCreated skip those).
    hwnd_ = CreateWindowExW(WS_EX_TOOLWINDOW, kEventsClass, L"", WS_POPUP, 0, 0, 0, 0, nullptr,
                            nullptr, wc.hInstance, this);
    if (!hwnd_) return;
    SetWindowLongPtrW(hwnd_, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));
    WTSRegisterSessionNotification(hwnd_, NOTIFY_FOR_THIS_SESSION);
    display_ = RegisterPowerSettingNotification(hwnd_, &GUID_SESSION_DISPLAY_STATUS,
                                                DEVICE_NOTIFY_WINDOW_HANDLE);
    power_ = RegisterPowerSettingNotification(hwnd_, &GUID_ACDC_POWER_SOURCE,
                                              DEVICE_NOTIFY_WINDOW_HANDLE);
    SYSTEM_POWER_STATUS status{};
    if (GetSystemPowerStatus(&status)) onBattery_ = status.ACLineStatus == 0;
  }

  ~Win32SystemEvents() override {
    if (display_) UnregisterPowerSettingNotification(display_);
    if (power_) UnregisterPowerSettingNotification(power_);
    if (hwnd_) {
      WTSUnRegisterSessionNotification(hwnd_);
      SetWindowLongPtrW(hwnd_, GWLP_USERDATA, 0);
      DestroyWindow(hwnd_);
    }
  }

  bool locked() const override { return locked_; }
  bool displayOff() const override { return displayOff_; }
  bool onBattery() const override { return onBattery_; }

 private:
  static LRESULT CALLBACK proc(HWND hwnd, UINT message, WPARAM wp, LPARAM lp) {
    auto* self = reinterpret_cast<Win32SystemEvents*>(GetWindowLongPtrW(hwnd, GWLP_USERDATA));
    if (self) self->handle(message, wp, lp);
    return DefWindowProcW(hwnd, message, wp, lp);
  }

  void handle(UINT message, WPARAM wp, LPARAM lp) {
    if (message == WM_WTSSESSION_CHANGE) {
      if (wp == WTS_SESSION_LOCK || wp == WTS_SESSION_UNLOCK) {
        locked_ = wp == WTS_SESSION_LOCK;
        if (callbacks_.locked) callbacks_.locked(locked_);
      }
    } else if (message == WM_POWERBROADCAST && wp == PBT_POWERSETTINGCHANGE && lp) {
      const auto* setting = reinterpret_cast<const POWERBROADCAST_SETTING*>(lp);
      if (setting->DataLength < sizeof(DWORD)) return;
      const DWORD value = *reinterpret_cast<const DWORD*>(setting->Data);
      if (IsEqualGUID(setting->PowerSetting, GUID_SESSION_DISPLAY_STATUS)) {
        // 0 off, 1 on, 2 dimmed: dimmed still shows the wallpaper.
        displayOff_ = value == 0;
        if (callbacks_.displayOff) callbacks_.displayOff(displayOff_);
      } else if (IsEqualGUID(setting->PowerSetting, GUID_ACDC_POWER_SOURCE)) {
        onBattery_ = value != 0;  // 0 AC, 1 DC (battery), 2 short-term (UPS)
        if (callbacks_.onBattery) callbacks_.onBattery(onBattery_);
      }
    } else if (message == taskbarCreated_ && taskbarCreated_ != 0) {
      if (callbacks_.explorerRestarted) callbacks_.explorerRestarted();
    }
  }

  SystemEventCallbacks callbacks_;
  HWND hwnd_ = nullptr;
  HPOWERNOTIFY display_ = nullptr;
  HPOWERNOTIFY power_ = nullptr;
  UINT taskbarCreated_ = 0;
  bool locked_ = false;
  bool displayOff_ = false;
  bool onBattery_ = false;
};

}  // namespace

std::unique_ptr<DesktopLayer> makeWin32DesktopLayer() {
  return std::make_unique<Win32DesktopLayer>();
}

std::unique_ptr<SystemEvents> makeWin32SystemEvents(SystemEventCallbacks callbacks) {
  return std::make_unique<Win32SystemEvents>(std::move(callbacks));
}

}  // namespace waku::livewall
