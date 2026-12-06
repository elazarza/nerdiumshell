import QtQuick

// Quickshell.I3's I3Workspace, so type annotations in a shell resolve. Nothing creates one on
// Windows: the I3 singleton's lists are empty.
QtObject {
    final property int id: 0
    final property string name: ""
    final property int number: -1
    final readonly property int num: number
    final property bool urgent: false
    final property bool active: false
    final property bool focused: false
    final property QtObject monitor: null
    final property var lastIpcObject: ({})

    function activate() {
    }
}
