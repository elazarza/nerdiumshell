#include "features/window_frames/qml/window_frames.h"

#include <utility>

#include "kernel/qt/live_desktop.h"

namespace waku::window_frames {

WindowFrames::WindowFrames(QObject* parent)
    : WindowFrames(kernel::liveDesktop() ? createSystemFramePainter() : nullptr, parent) {}

WindowFrames::WindowFrames(std::unique_ptr<FramePainter> painter, QObject* parent)
    : QObject(parent), painter_(std::move(painter)) {
  pending_.setSingleShot(true);
  pending_.setInterval(0);
  connect(&pending_, &QTimer::timeout, this, &WindowFrames::apply);
}

WindowFrames::~WindowFrames() { restore(); }

void WindowFrames::setEnabled(bool enabled) {
  if (enabled == enabled_) return;
  enabled_ = enabled;
  pending_.start();
  emit changed();
}

void WindowFrames::setColor(QColor& target, const QColor& color) {
  if (target == color) return;
  target = color;
  pending_.start();
  emit changed();
}

void WindowFrames::apply() {
  if (!painter_) return;
  if (!enabled_) {
    restore();
    return;
  }
  front_ = painter_->foreground();
  painted_.clear();  // handles of closed windows go too
  for (const WindowId window : painter_->windows()) paint(window);
  if (watching_) return;
  watching_ = true;
  painter_->watch(
      [this](WindowId window) {
        if (painter_->hasFrame(window)) paint(window);
      },
      [this](WindowId window) { activated(window); });
}

void WindowFrames::paint(WindowId window) {
  painted_.insert(window);
  painter_->paint(window, {window == front_ ? activeBorder_ : border_, caption_, captionText_});
}

void WindowFrames::activated(WindowId window) {
  const WindowId before = std::exchange(front_, window);
  if (before != window && painted_.contains(before)) {
    if (painter_->hasFrame(before)) {
      paint(before);
    } else {
      painted_.erase(before);
    }
  }
  if (painter_->hasFrame(window)) paint(window);
}

void WindowFrames::restore() {
  if (!painter_) return;
  if (watching_) painter_->stop();
  watching_ = false;
  for (const WindowId window : std::exchange(painted_, {})) painter_->paint(window, {});
}

}  // namespace waku::window_frames
