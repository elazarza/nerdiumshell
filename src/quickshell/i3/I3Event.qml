import QtQuick

// Quickshell.I3's I3Event (the payload of rawEvent and ipcEvent), so type annotations resolve.
// Never emitted on Windows.
QtObject {
    final property string type: ""
    final property string data: ""
}
