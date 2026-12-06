# The QML module `Quickshell.I3`: the type names of Quickshell's i3/Sway IPC module, so shells
# written for it load. Windows has no i3: the lists are empty, the focused objects null, dispatch
# does nothing and no event fires (the same shim as Quickshell.Hyprland).
waku_quickshell_qml_module(waku_quickshell_i3 Quickshell.I3
  QML_FILES
    I3Event.qml
    I3IpcListener.qml
    I3Monitor.qml
    I3Workspace.qml
  SINGLETONS
    I3.qml
  DEPENDENCIES waku)
