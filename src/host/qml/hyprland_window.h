#pragma once

#include <QtQml/qqmlregistration.h>

#include <QObject>
#include <QPointer>

#include "host/qml/region.h"

namespace waku::host {

class QsWindow;

// Quickshell.Hyprland's HyprlandWindow, an attached object of a shell window:
//
//     PanelWindow { HyprlandWindow.opacity: 0.85 }
//
// `opacity` fades the whole window, content included, as Hyprland's surface opacity does (the
// native window's opacity). `visibleMask` is kept for the shell to read; Windows has no
// per-surface visible mask, so it is not applied (use the window's `mask` for input).
class HyprlandWindow : public QObject {
  Q_OBJECT
  QML_ELEMENT
  QML_UNCREATABLE("HyprlandWindow is an attached property of a shell window")
  QML_ATTACHED(waku::host::HyprlandWindow)
  Q_PROPERTY(qreal opacity READ opacity WRITE setOpacity NOTIFY opacityChanged FINAL)
  Q_PROPERTY(waku::host::Region* visibleMask READ visibleMask WRITE setVisibleMask NOTIFY
                 visibleMaskChanged FINAL)

 public:
  explicit HyprlandWindow(QObject* attachee = nullptr);
  static HyprlandWindow* qmlAttachedProperties(QObject* object) {
    return new HyprlandWindow(object);
  }

  qreal opacity() const { return opacity_; }
  void setOpacity(qreal opacity);
  Region* visibleMask() const { return mask_; }
  void setVisibleMask(Region* mask);

 signals:
  void opacityChanged();
  void visibleMaskChanged();

 private:
  void apply();

  QPointer<QsWindow> window_;
  QPointer<Region> mask_;
  qreal opacity_ = 1.0;
};

}  // namespace waku::host
