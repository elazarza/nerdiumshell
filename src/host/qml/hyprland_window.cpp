#include "host/qml/hyprland_window.h"

#include <QQuickWindow>
#include <algorithm>

#include "host/qml/qs_window.h"

namespace waku::host {

HyprlandWindow::HyprlandWindow(QObject* attachee)
    : QObject(attachee), window_(qobject_cast<QsWindow*>(attachee)) {
  // The native window may be shown (or made again) after the opacity is set.
  if (window_)
    connect(window_, &QsWindow::backingWindowVisibleChanged, this, &HyprlandWindow::apply);
}

void HyprlandWindow::setOpacity(qreal opacity) {
  opacity = std::clamp(opacity, 0.0, 1.0);
  if (qFuzzyCompare(opacity, opacity_)) return;
  opacity_ = opacity;
  emit opacityChanged();
  apply();
}

void HyprlandWindow::setVisibleMask(Region* mask) {
  if (mask == mask_) return;
  mask_ = mask;
  emit visibleMaskChanged();
}

void HyprlandWindow::apply() {
  if (!window_) return;
  if (QQuickWindow* native = window_->backingWindow()) native->setOpacity(opacity_);
}

}  // namespace waku::host
