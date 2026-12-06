import QtQuick

// Quickshell.I3's I3IpcListener: subscribes to i3 IPC events. Windows has no i3, so ipcEvent never
// fires; `subscriptions` is kept so a shell can bind it.
QtObject {
    final property list<string> subscriptions

    signal ipcEvent(var event)
}
