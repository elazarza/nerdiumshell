pragma ComponentBehavior: Bound
import QtQuick
import Quickshell as Q
import waku
import waku.services as S

// Nerdium: the bar, the dock, the Nerdium menu, the theme and background pickers, the monitor and
// the background rotator. Everything you can change is in <config home>\nerdium.json (the menu
// writes it). This folder is Nerdium's and is replaced on update; your shell.qml uses it:
//
//     import "nerdium" as Nerdium
//     Nerdium.Shell {}
//
// Opening the menu: the NerdiumShell button in the control center, a right click on Start,
// Win+Alt+Space (settings.menu.hotkey), or `wakuc call nerdium menu`.
ShellRoot {
    id: shell

    readonly property string home: S.Shell.env("NERDIUM_HOME")
    readonly property string configHome: Q.Quickshell.shellPath("").replace(/[\\\/]$/, "")
    property bool rebuilding: false

    function openMenu() {
        menuWindow.toggle();
    }

    property Settings settings: Settings {
        path: Q.Quickshell.shellPath("nerdium.json")
    }

    property Icons icons: Icons {
        home: shell.home
        pack: shell.settings.data.icons
    }

    property Tool tool: Tool {
        home: shell.home
    }

    // The NerdiumShell logo font: the mark is U+E001.
    FontLoader {
        id: brand
        source: Qt.resolvedUrl("NerdiumShellPrismaticCut.ttf")
    }

    // A panel moved to another edge is built again, so its windows and work area start clean.
    // Only a change after start counts: the first value is the layout the shell starts with.
    readonly property string layoutKey: shell.settings.data.bar.edge + "|" + shell.settings.data.dock.edge + "|" + shell.settings.data.dock.merged
    property string builtLayout: ""
    onLayoutKeyChanged: {
        if (shell.builtLayout !== "" && shell.builtLayout !== shell.layoutKey) {
            shell.rebuilding = true;
            rebuildTimer.restart();
        }
        shell.builtLayout = shell.layoutKey;
    }
    Component.onCompleted: shell.builtLayout = shell.layoutKey

    Timer {
        id: rebuildTimer
        interval: 50
        onTriggered: shell.rebuilding = false
    }

    Bar {
        settings: shell.settings
        icons: shell.icons
        rebuilding: shell.rebuilding
        brandFont: brand.name
        onMenuRequested: shell.openMenu()
    }

    Dock {
        settings: shell.settings
        icons: shell.icons
        rebuilding: shell.rebuilding
        onMenuRequested: shell.openMenu()
    }

    FloatingDock {
        settings: shell.settings
        icons: shell.icons
        rebuilding: shell.rebuilding
        onMenuRequested: shell.openMenu()
    }

    Menu {
        id: menuWindow
        brandFont: brand.name
        settings: shell.settings
        icons: shell.icons
        tool: shell.tool
        configHome: shell.configHome
        onThemesRequested: pickerWindow.open("themes")
        onBackgroundsRequested: pickerWindow.open("backgrounds")
        onMonitorRequested: monitorWindow.open()
    }

    Carousel {
        id: pickerWindow
        tool: shell.tool
    }

    Monitor {
        id: monitorWindow
        icons: shell.icons
        home: shell.home
    }

    // ---------------------------------------------------------------- background rotation

    readonly property var rotation: shell.settings.data.rotation

    function rotateArgs(ifDue) {
        return ["rotate", "-Minutes", String(shell.rotation.minutes)].concat(ifDue ? ["-IfDue"] : []).concat(shell.rotation.perMonitor ? ["-PerMonitor"] : []).concat(shell.rotation.shuffle ? [] : ["-NoShuffle"]);
    }

    Timer {
        interval: Math.max(1, shell.rotation.minutes) * 60000
        repeat: true
        running: shell.rotation.enabled
        onTriggered: shell.tool.theme(shell.rotateArgs(false))
    }

    // A rotation that fell due while Nerdium was not running happens on start.
    Timer {
        interval: 4000
        running: shell.rotation.enabled
        onTriggered: shell.tool.theme(shell.rotateArgs(true))
    }

    // ---------------------------------------------------------------- updates

    // Once per start, a while after it (sign-in is busy and the network may not be up yet): a
    // newer release is installed and the bar comes back on it. Detached, so it outlives this bar.
    Timer {
        interval: 45000
        running: shell.settings.data.update.onStart !== false
        onTriggered: shell.tool.nerdium(["update", "auto"])
    }

    // ---------------------------------------------------------------- keyboard and wakuc

    GlobalShortcut {
        name: "nerdium-menu"
        keys: shell.settings.data.menu.hotkey
        onPressed: shell.openMenu()
    }

    IpcHandler {
        target: "nerdium"

        function menu(): void {
            menuWindow.open();
        }
        function themes(): void {
            pickerWindow.open("themes");
        }
        function backgrounds(): void {
            pickerWindow.open("backgrounds");
        }
        function monitor(): void {
            monitorWindow.toggle();
        }
    }
}
