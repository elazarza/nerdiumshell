#pragma once

// The `Quickshell.Hyprland` module's C++ types: HyprlandWindow (host/qml/) registered under
// Quickshell's name. No code: the declaration only carries the registration (QML_FOREIGN).

#include <QtQml/qqmlregistration.h>

#include <QObject>

#include "host/qml/hyprland_window.h"

namespace waku::quickshell {

struct QsHyprlandWindow {
  Q_GADGET
  QML_FOREIGN(waku::host::HyprlandWindow)
  QML_NAMED_ELEMENT(HyprlandWindow)
  QML_UNCREATABLE("HyprlandWindow is an attached property of a shell window")
};

}  // namespace waku::quickshell
