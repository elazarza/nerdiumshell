import QtQuick

// Quickshell.Services.Polkit's PolkitAgent. polkit is Linux's privilege prompt; on Windows that is
// UAC, which runs on the secure desktop and cannot be answered by a shell. The agent never
// registers, `flow` stays null and authenticationRequestStarted never fires.
QtObject {
    property string path: ""
    final readonly property bool isRegistered: false
    final readonly property bool isActive: false
    final readonly property QtObject flow: null

    signal authenticationRequestStarted
}
