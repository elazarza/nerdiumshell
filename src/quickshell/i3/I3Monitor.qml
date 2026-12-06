import QtQuick

// Quickshell.I3's I3Monitor, so type annotations in a shell resolve. Nothing creates one on
// Windows: the I3 singleton's lists are empty.
QtObject {
    final property int id: 0
    final property string name: ""
    final property bool power: false
    final property QtObject activeWorkspace: null
    final readonly property QtObject focusedWorkspace: activeWorkspace
    final property int x: 0
    final property int y: 0
    final property int width: 0
    final property int height: 0
    final property real scale: 1.0
    final property bool focused: false
    final property var lastIpcObject: ({})
}
