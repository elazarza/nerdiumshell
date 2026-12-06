#pragma once

// The `Quickshell.Wayland` module's types: the layer-shell attached properties and enums of
// host/qml/ registered under Quickshell's names. No code: each declaration only carries the
// registration (QML_FOREIGN).

#include <QtQml/qqmlregistration.h>

#include <QObject>

#include "features/desktop_state/qml/idle_inhibitor.h"
#include "host/qml/background_effect.h"
#include "host/qml/window_enums.h"
#include "host/qml/wlr_layershell.h"

namespace waku::quickshell {

struct QsBackgroundEffect {
  Q_GADGET
  QML_FOREIGN(waku::host::BackgroundEffect)
  QML_NAMED_ELEMENT(BackgroundEffect)
  QML_UNCREATABLE("BackgroundEffect is an attached property of a shell window")
};

struct QsWlrLayershell {
  Q_GADGET
  QML_FOREIGN(waku::host::WlrLayershell)
  QML_NAMED_ELEMENT(WlrLayershell)
  QML_UNCREATABLE("WlrLayershell is an attached property of PanelWindow")
};

struct QsIdleInhibitor {
  Q_GADGET
  QML_FOREIGN(waku::desktop_state::IdleInhibitor)
  QML_NAMED_ELEMENT(IdleInhibitor)
};

namespace QsWlrLayer {
Q_NAMESPACE
QML_FOREIGN_NAMESPACE(waku::host::WlrLayer)
QML_NAMED_ELEMENT(WlrLayer)
}  // namespace QsWlrLayer

namespace QsWlrKeyboardFocus {
Q_NAMESPACE
QML_FOREIGN_NAMESPACE(waku::host::WlrKeyboardFocus)
QML_NAMED_ELEMENT(WlrKeyboardFocus)
}  // namespace QsWlrKeyboardFocus

}  // namespace waku::quickshell
