import QtQuick
import Quickshell as Q
import Quickshell.Io
import waku
import ".." as Nerdium

// Nerdium's desktop layer: a second waku process that draws only the live wallpapers and the
// cyberspace background (and, later, the dashboards) in the desktop layer, above the wallpaper and below the desktop icons. The bar
// starts it when they are on (Shell.qml) and quits it when they are off:
//
//     nerdium.exe --config-home <config home>\nerdium\desktop --keep-taskbar --no-app-bar --no-tray --no-keys --no-tiling
//
// A process of its own because a window in the desktop layer is a child of a window of File
// Explorer, and Windows then shares the input of that window's thread with Explorer's: here that is
// harmless, in the bar it froze the dock. Its settings are the bar's (nerdium.json).
ShellRoot {
    id: desk

    // <config home>\nerdium\desktop -> <config home>
    readonly property string configHome: Q.Quickshell.shellPath("").replace(/[\\\/]$/, "").replace(/[\\\/]nerdium[\\\/]desktop$/, "")

    Nerdium.Settings {
        id: prefs
        path: desk.configHome + "/nerdium.json"
    }

    Nerdium.LiveWallpaper {
        settings: prefs
        configHome: desk.configHome
        skipScreen: cyber.screenName
    }

    Nerdium.Cyberspace {
        id: cyber
        settings: prefs
        configHome: desk.configHome
    }

    // nerdiumctl --config-home <this folder> call cyberspace fly: into flight mode, or out of it.
    IpcHandler {
        target: "cyberspace"

        function fly(): void {
            cyber.fly();
        }
    }
}
