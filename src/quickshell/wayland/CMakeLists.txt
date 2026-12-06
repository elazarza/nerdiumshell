# The QML module `Quickshell.Wayland`: the layer-shell vocabulary ported shells use on a
# PanelWindow (`WlrLayershell.layer`, `.keyboardFocus`, `.namespace`, `.exclusionMode`) and its
# enums, mapped onto the PanelWindow's own state (qml/wayland_types.h), IdleInhibitor from the
# desktop_state feature, IdleMonitor over the idle time (IdleMonitor.qml), and ToplevelManager and
# Toplevel over the taskbar service. WlSessionLock hands locking to the Windows lock screen;
# ShortcutInhibitor never activates (Windows keeps its system keys).
waku_quickshell_qml_module(waku_quickshell_wayland Quickshell.Wayland
  QML_FILES
    IdleMonitor.qml
    ScreencopyView.qml
    ShortcutInhibitor.qml
    Toplevel.qml
    WlSessionLock.qml
    WlSessionLockSurface.qml
  SINGLETONS
    ToplevelManager.qml
  SOURCES qml/wayland_types.h
  DEPENDENCIES waku waku.services)
