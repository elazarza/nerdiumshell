#include <windows.h>
#include <dwmapi.h>

#include "features/window_frames/frame_painter.h"
#include "kernel/win32/winevent_hook.h"

namespace waku::window_frames {
namespace {

// DWMWINDOWATTRIBUTE values of Windows 11 (build 22000); older versions refuse them, harmlessly.
constexpr DWORD kBorderColor = 34;
constexpr DWORD kCaptionColor = 35;
constexpr DWORD kTextColor = 36;
constexpr COLORREF kDefaultColor = 0xFFFFFFFF;

HWND handleOf(FramePainter::WindowId window) { return reinterpret_cast<HWND>(window); }

COLORREF colorRef(const QColor& color) {
  return color.isValid() ? RGB(color.red(), color.green(), color.blue()) : kDefaultColor;
}

bool framed(HWND window) {
  if (!IsWindowVisible(window) || GetAncestor(window, GA_ROOT) != window) return false;
  const LONG_PTR style = GetWindowLongPtrW(window, GWL_STYLE);
  if ((style & WS_CHILD) || !(style & (WS_CAPTION | WS_THICKFRAME) & ~WS_BORDER)) return false;
  if (GetWindowLongPtrW(window, GWL_EXSTYLE) & WS_EX_NOACTIVATE) return false;
  DWORD process = 0;
  GetWindowThreadProcessId(window, &process);
  return process != 0 && process != GetCurrentProcessId();
}

class SystemFramePainter final : public FramePainter {
 public:
  std::vector<WindowId> windows() override {
    std::vector<WindowId> found;
    EnumWindows(
        [](HWND window, LPARAM out) -> BOOL {
          if (framed(window)) {
            reinterpret_cast<std::vector<WindowId>*>(out)->push_back(
                reinterpret_cast<WindowId>(window));
          }
          return TRUE;
        },
        reinterpret_cast<LPARAM>(&found));
    return found;
  }

  bool hasFrame(WindowId window) override { return framed(handleOf(window)); }

  WindowId foreground() override { return reinterpret_cast<WindowId>(GetForegroundWindow()); }

  void paint(WindowId window, const FrameColors& colors) override {
    set(window, kBorderColor, colors.border);
    set(window, kCaptionColor, colors.caption);
    set(window, kTextColor, colors.text);
  }

  void watch(std::function<void(WindowId)> appeared,
             std::function<void(WindowId)> activated) override {
    const auto windowOnly = [](std::function<void(WindowId)> callback) {
      return [callback = std::move(callback)](unsigned, std::uintptr_t window, long object,
                                              long child) {
        if (window && object == OBJID_WINDOW && child == CHILDID_SELF) callback(window);
      };
    };
    shown_.install(EVENT_OBJECT_SHOW, EVENT_OBJECT_SHOW, windowOnly(std::move(appeared)));
    // Own windows count here: with the bar's menu in front, no other window is the active one.
    front_.install(EVENT_SYSTEM_FOREGROUND, EVENT_SYSTEM_FOREGROUND,
                   windowOnly(std::move(activated)), false);
  }

  void stop() override {
    shown_.uninstall();
    front_.uninstall();
  }

 private:
  static void set(WindowId window, DWORD attribute, const QColor& color) {
    const COLORREF value = colorRef(color);
    DwmSetWindowAttribute(handleOf(window), attribute, &value, sizeof(value));
  }

  kernel::WinEventHook shown_;
  kernel::WinEventHook front_;
};

}  // namespace

std::unique_ptr<FramePainter> createSystemFramePainter() {
  return std::make_unique<SystemFramePainter>();
}

}  // namespace waku::window_frames
