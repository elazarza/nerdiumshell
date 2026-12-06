import QtQuick

// Quickshell.Wayland's ShortcutInhibitor: asks the compositor to pass its own shortcuts to a
// window. Windows keeps Win+L, Ctrl+Alt+Del and the other system keys for itself, so the
// inhibitor never becomes active; `enabled` and `window` are kept so a shell can bind them.
QtObject {
    property bool enabled: false
    property QtObject window: null
    final readonly property bool active: false

    signal cancelled
}
