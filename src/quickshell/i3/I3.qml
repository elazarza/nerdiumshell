pragma Singleton
import QtQuick
import waku as W

// Quickshell.I3's `I3` singleton (i3 and Sway IPC), for QML written for Quickshell. Windows has no
// i3: as with Quickshell.Hyprland this is a compile-compatibility shim. The lists are empty models,
// the focused objects are null, dispatch does nothing and no event fires, so a shell that reads them
// loads and shows its "no window manager" state.
QtObject {
    final readonly property string socketPath: ""
    final readonly property QtObject focusedWorkspace: null
    final readonly property QtObject focusedMonitor: null
    final readonly property W.ScriptModel monitors: W.ScriptModel {}
    final readonly property W.ScriptModel workspaces: W.ScriptModel {}

    // Never emitted: there is no IPC socket.
    signal rawEvent(var event)
    signal connected

    function dispatch(request) {
    }

    function refreshMonitors() {
    }

    function refreshWorkspaces() {
    }

    function findWorkspaceByName(name) {
        return null;
    }

    function findMonitorByName(name) {
        return null;
    }

    function monitorFor(screen) {
        return null;
    }
}
