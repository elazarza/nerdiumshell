import QtQuick
import waku.services as S

// Quickshell.Wayland's WlSessionLock, mapped onto the Windows lock screen. Setting `locked` locks
// the workstation (LockWorkStation, as Win+L does): Windows then shows its own secure lock screen
// and checks the password itself, which no shell surface can do safely on Windows. The `surface`
// component is kept but never shown. Once Windows holds the lock, `locked` returns to false and
// unlock() fires, so the shell's state matches the desktop the user comes back to.
QtObject {
    id: root

    property bool locked: false
    final readonly property bool secure: false
    default property Component surface: null

    // Fired once the lock is handed to Windows (the shell's own lock state ends there).
    signal unlock

    onLockedChanged: {
        if (!locked)
            return;
        S.ControlCenter.requestAction("lock");
        handOff.restart();
    }

    final readonly property Timer handOffTimer: Timer {
        id: handOff
        interval: 250
        onTriggered: {
            root.locked = false;
            root.unlock();
        }
    }
}
