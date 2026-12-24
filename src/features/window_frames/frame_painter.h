#pragma once

#include <QColor>
#include <cstdint>
#include <functional>
#include <memory>
#include <vector>

namespace waku::window_frames {

// The colours of one window's frame. An invalid colour is Windows' own.
struct FrameColors {
  QColor border;
  QColor caption;
  QColor text;

  bool operator==(const FrameColors&) const = default;
};

// The windows of other programs and their frames. GUI thread only. Real:
// win32/frame_painter_win.cpp. Tests pass a fake: no test ever paints a real window.
class FramePainter {
 public:
  using WindowId = std::uintptr_t;

  virtual ~FramePainter() = default;
  // Every open window of another program that has a frame.
  virtual std::vector<WindowId> windows() = 0;
  // Whether `window` is such a window.
  virtual bool hasFrame(WindowId window) = 0;
  // The window in front, 0 when there is none.
  virtual WindowId foreground() = 0;
  // Paints one frame. A window that is gone or refuses is skipped.
  virtual void paint(WindowId window, const FrameColors& colors) = 0;
  // Calls `appeared` for a window that is shown and `activated` for the one that comes to the
  // front, until stop(). The calls arrive on the GUI thread, unfiltered.
  virtual void watch(std::function<void(WindowId)> appeared,
                     std::function<void(WindowId)> activated) = 0;
  virtual void stop() = 0;
};

std::unique_ptr<FramePainter> createSystemFramePainter();

}  // namespace waku::window_frames
