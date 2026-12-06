#include <windows.h>

#include <QString>
#include <algorithm>

#include "features/desktop_state/desktop_probe.h"
#include "kernel/qt/live_desktop.h"

namespace waku::desktop_state {
namespace {

// Documented Win32 only: GetKeyState, GetForegroundWindow, GetWindowThreadProcessId,
// GetKeyboardLayout, GetKeyboardLayoutList, ActivateKeyboardLayout, PostMessageW
// (WM_INPUTLANGCHANGEREQUEST), LCIDToLocaleName, GetLocaleInfoEx, GetLastInputInfo, GetTickCount,
// SetThreadExecutionState.

QString localeInfo(const wchar_t* localeName, LCTYPE type) {
  wchar_t buffer[128];
  const int size = GetLocaleInfoEx(localeName, type, buffer, static_cast<int>(std::size(buffer)));
  return size > 1 ? QString::fromWCharArray(buffer, size - 1) : QString();
}

class SystemProbe final : public DesktopProbe {
 public:
  LockKeys lockKeys() override {
    LockKeys keys;
    keys.caps = (GetKeyState(VK_CAPITAL) & 1) != 0;
    keys.num = (GetKeyState(VK_NUMLOCK) & 1) != 0;
    keys.scroll = (GetKeyState(VK_SCROLL) & 1) != 0;
    return keys;
  }

  KeyboardLayoutInfo keyboardLayout() override {
    DWORD thread = 0;
    if (const HWND target = targetWindow()) thread = GetWindowThreadProcessId(target, nullptr);
    const HKL layout = GetKeyboardLayout(thread);  // thread 0 is the calling thread
    if (!layout) return {};
    // The names depend on the handle alone, so the locale lookups run only when it changes.
    if (layout == cachedHandle_) return cachedInfo_;
    KeyboardLayoutInfo info = infoFor(layout);
    if (info.id.isEmpty()) return {};
    cachedHandle_ = layout;
    cachedInfo_ = info;
    return info;
  }

  std::vector<KeyboardLayoutInfo> keyboardLayouts() override {
    std::vector<KeyboardLayoutInfo> result;
    for (HKL layout : installedLayouts()) {
      KeyboardLayoutInfo info = infoFor(layout);
      if (!info.id.isEmpty()) result.push_back(std::move(info));
    }
    return result;
  }

  bool activateKeyboardLayout(const QString& id) override {
    for (HKL layout : installedLayouts()) {
      if (idOf(layout) != id) continue;
      const HWND target = targetWindow();
      // The documented request a window gets when the user switches the input language; the
      // app's thread (and, with the default per-user setting, the whole session) switches.
      if (target)
        PostMessageW(target, WM_INPUTLANGCHANGEREQUEST, 0, reinterpret_cast<LPARAM>(layout));
      ActivateKeyboardLayout(layout, 0);
      cachedHandle_ = nullptr;
      return true;
    }
    return false;
  }

  std::optional<double> idleSeconds() override {
    LASTINPUTINFO info{};
    info.cbSize = sizeof(info);
    if (!GetLastInputInfo(&info)) return std::nullopt;
    // Both are 32-bit tick counts; the unsigned difference survives the 49-day wrap.
    const DWORD elapsed = GetTickCount() - info.dwTime;
    return elapsed / 1000.0;
  }

  void setKeepAwake(bool keepAwake) override {
    const EXECUTION_STATE state =
        keepAwake ? (ES_CONTINUOUS | ES_DISPLAY_REQUIRED | ES_SYSTEM_REQUIRED) : ES_CONTINUOUS;
    if (!SetThreadExecutionState(state)) {
      // Nothing to do: the machine just keeps its normal sleep rules.
    }
  }

 private:
  static QString idOf(HKL layout) {
    return QStringLiteral("%1").arg(static_cast<quint32>(reinterpret_cast<UINT_PTR>(layout)), 8, 16,
                                    QLatin1Char('0'));
  }

  static std::vector<HKL> installedLayouts() {
    const int count = GetKeyboardLayoutList(0, nullptr);
    if (count <= 0) return {};
    std::vector<HKL> layouts(static_cast<size_t>(count));
    const int got = GetKeyboardLayoutList(count, layouts.data());
    layouts.resize(static_cast<size_t>(std::max(0, got)));
    return layouts;
  }

  static KeyboardLayoutInfo infoFor(HKL layout) {
    const LANGID language = LOWORD(reinterpret_cast<UINT_PTR>(layout));
    wchar_t name[LOCALE_NAME_MAX_LENGTH];
    if (LCIDToLocaleName(MAKELCID(language, SORT_DEFAULT), name, static_cast<int>(std::size(name)),
                         0) <= 0) {
      return {};
    }
    KeyboardLayoutInfo info;
    info.shortName = localeInfo(name, LOCALE_SISO639LANGNAME).toUpper();
    info.displayName = localeInfo(name, LOCALE_SLOCALIZEDDISPLAYNAME);
    info.id = idOf(layout);
    return info;
  }

  // The window whose layout counts: the foreground window, or, while a window of this process
  // (the bar, a popup) is in front, the last foreground window of another process.
  HWND targetWindow() {
    const HWND foreground = GetForegroundWindow();
    DWORD pid = 0;
    if (foreground) GetWindowThreadProcessId(foreground, &pid);
    if (foreground && pid != GetCurrentProcessId()) {
      lastExternal_ = foreground;
      return foreground;
    }
    if (lastExternal_ && IsWindow(lastExternal_)) return lastExternal_;
    return foreground;
  }

  HWND lastExternal_ = nullptr;
  HKL cachedHandle_ = nullptr;
  KeyboardLayoutInfo cachedInfo_;
};

}  // namespace

std::unique_ptr<DesktopProbe> createSystemDesktopProbe() { return std::make_unique<SystemProbe>(); }

IdleInhibitCounter& systemIdleInhibitCounter() {
  // The probe outlives the counter: it is constructed first, destroyed last.
  static const std::unique_ptr<DesktopProbe> probe =
      kernel::liveDesktop() ? createSystemDesktopProbe() : nullptr;
  static IdleInhibitCounter counter(probe.get());
  return counter;
}

}  // namespace waku::desktop_state
