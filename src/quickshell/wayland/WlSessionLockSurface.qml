import QtQuick

// Quickshell.Wayland's WlSessionLockSurface, so a lock screen shell's surface component compiles.
// Never shown on Windows: WlSessionLock hands locking to the Windows lock screen.
QtObject {
    property color color: "black"
    final readonly property bool visible: false
    final readonly property int width: 0
    final readonly property int height: 0
    final readonly property QtObject screen: null
    final readonly property Item contentItem: Item {}
    default property list<QtObject> data
}
