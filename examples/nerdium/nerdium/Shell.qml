pragma ComponentBehavior: Bound
import QtQuick
import Quickshell as Q
import waku
import waku.services as S
import Quickshell.Io

// Nerdium: the bar, the dock, the shortcut docks, the Nerdium menu, the theme and background pickers, the monitor and
// the background rotator. Everything you can change is in <config home>\nerdium.json (the menu
// writes it). This folder is Nerdium's and is replaced on update; your shell.qml uses it:
//
//     import "nerdium" as Nerdium
//     Nerdium.Shell {}
//
// Opening the menu: the NerdiumShell button in the control center, a right click on Start,
// Win+Alt+Space (settings.menu.hotkey), or `nerdiumctl call nerdium menu`.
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

    // What the active theme makes the bar and the dock of (nerdium\material.json in the theme).
    property Material material: Material {
        configHome: shell.configHome
        motion: (shell.settings.data.glass || {}).motion || "theme"
    }

    // The active theme's colours for the Dynamic Glass dock.
    property GlassPalette glassColors: GlassPalette {
        configHome: shell.configHome
        theme: shell.material.theme
    }

    // ---------------------------------------------------------------- the theme in other programs

    // Window borders and title bars, live.
    S.WindowFrames {
        enabled: (shell.settings.data.apps || {}).frames !== false && shell.material.theme !== ""
        activeBorder: shell.glassColors.accent
        border: shell.glassColors.line
        caption: shell.glassColors.body
        captionText: shell.glassColors.text
    }

    // Windows' own colours, Windows Terminal and VS Code: waku-theme reads the switches, writes what
    // changed and puts back what is switched off. On start (a theme change reloads the shell), and
    // once a switch settles.
    readonly property string appSwitches: JSON.stringify(shell.settings.data.apps || {}) + shell.material.theme
    onAppSwitchesChanged: appsTimer.restart()
    Timer {
        id: appsTimer
        interval: 1500
        running: true
        onTriggered: shell.tool.theme(["apps", "sync"])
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
        material: shell.material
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
        material: shell.material
        glassColors: shell.glassColors
        rebuilding: shell.rebuilding
        onMenuRequested: shell.openMenu()
    }

    // One per shortcut dock in the settings.
    Instantiator {
        model: shell.settings.shortcutDocks().length

        ShortcutDock {
            required property int index

            slot: index
            settings: shell.settings
            material: shell.material
            glassColors: shell.glassColors
            rebuilding: shell.rebuilding
        }
    }

    Menu {
        id: menuWindow
        brandFont: brand.name
        settings: shell.settings
        icons: shell.icons
        tool: shell.tool
        configHome: shell.configHome
        rotateWith: extra => shell.tool.theme(shell.rotateArgs(false, extra))
        onThemesRequested: pickerWindow.open("themes")
        onInstallThemesRequested: pickerWindow.open("install")
        onBackgroundsRequested: pickerWindow.open("backgrounds")
        onMonitorRequested: monitorWindow.open()
        onCyberspaceRequested: shell.flyCyberspace()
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

    // The rotate command with the settings; `extra` adds -Previous, -Screen N or -Show.
    function rotateArgs(ifDue, extra) {
        const r = shell.rotation;
        const a = r.animated || {};
        let args = ["rotate", "-Minutes", String(r.minutes)].concat(ifDue ? ["-IfDue"] : []).concat(r.perMonitor ? ["-PerMonitor"] : []).concat(r.shuffle ? [] : ["-NoShuffle"]);
        if (r.folder)
            args = args.concat(["-Folder", r.folder]);
        args = args.concat(["-AnimatedMode", a.mode || "off", "-Chance", String(a.chance !== undefined ? a.chance : 0.34), "-AnimatedFolders", (a.folders || []).join(",")]);
        if (a.gifs === false)
            args.push("-NoGifs");
        if (a.videos === false)
            args.push("-NoVideos");
        if ((r.screens || []).length > 0)
            args = args.concat(["-Screens", r.screens.join(",")]);
        return args.concat(extra || []);
    }

    // The next rotation now (WallRotate's Win+Ctrl+R), on the rotating screens.
    GlobalShortcut {
        name: "nerdium-rotate"
        keys: shell.rotation.hotkey || ""
        onPressed: shell.tool.theme(shell.rotateArgs(false))
    }

    // Live wallpapers run in a process of their own (nerdium\desktop\shell.qml): a window in the
    // desktop layer shares its thread's input with File Explorer's, which here froze the dock.
    // Started while they are on, quit when they go off; a second start of a running one does
    // nothing (one waku per config home).
    readonly property string desktopHome: shell.configHome + "\\nerdium\\desktop"
    readonly property bool cyberspaceOn: (shell.settings.data.cyberspace || {}).enabled === true
    readonly property bool desktopLayerWanted: ((shell.rotation.animated || {}).mode || "off") !== "off" || shell.pinnedAnimated || shell.cyberspaceOn

    // Into the cyberspace background's flight mode, or out of it (Cyberspace.qml, which runs in
    // the desktop layer's process).
    function flyCyberspace() {
        if (shell.cyberspaceOn)
            S.Shell.start(shell.home + "\\nerdiumctl.exe", ["--config-home", shell.desktopHome, "call", "cyberspace", "fly"]);
    }
    GlobalShortcut {
        name: "nerdium-cyberspace"
        keys: shell.cyberspaceOn ? (shell.settings.data.cyberspace.hotkey || "") : ""
        onPressed: shell.flyCyberspace()
    }

    // An animated background picked by hand in the background picker (waku-theme writes it to
    // themes\.rotate.json as `pinned`): it plays even while the rotation's animated mode is off.
    property bool pinnedAnimated: false
    FileView {
        path: shell.configHome + "/themes/.rotate.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const state = JSON.parse(text());
                shell.pinnedAnimated = (state && state.live ? state.live : []).some(e => e && e.pinned === true && !!e.animated);
            } catch (e) {
                shell.pinnedAnimated = false;
            }
        }
        onLoadFailed: shell.pinnedAnimated = false
    }

    function syncDesktopLayer() {
        if (shell.desktopLayerWanted)
            S.Shell.start(shell.home + "\\nerdium.exe", ["--config-home", shell.desktopHome, "--keep-taskbar", "--no-app-bar", "--no-tray", "--no-keys", "--no-tiling", "--supervise"]);
        else
            S.Shell.start(shell.home + "\\nerdiumctl.exe", ["--config-home", shell.desktopHome, "quit"]);
    }
    onDesktopLayerWantedChanged: desktopTimer.restart()

    // After the settings have loaded (they start as the defaults), and once a change settles.
    Timer {
        id: desktopTimer
        interval: 1500
        running: true
        onTriggered: shell.syncDesktopLayer()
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

    // After the PC wakes from sleep or hibernation, the same, a while after (the network comes
    // back late). Timers do not run while the PC sleeps, so a tick that comes much later than the
    // last one means it slept.
    Timer {
        property real last: Date.now()

        interval: 30000
        repeat: true
        running: shell.settings.data.update.onWake !== false
        onRunningChanged: last = Date.now()
        onTriggered: {
            const now = Date.now();
            if (now - last > 5 * 60000)
                wakeUpdate.restart();
            last = now;
        }
    }
    Timer {
        id: wakeUpdate
        interval: 45000
        onTriggered: shell.tool.nerdium(["update", "auto"])
    }

    // ---------------------------------------------------------------- keyboard and nerdiumctl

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
        function cyberspace(): void {
            shell.flyCyberspace();
        }
        // nerdium background next | previous | screen N (the rotation, with the settings).
        function backgroundNext(): void {
            shell.tool.theme(shell.rotateArgs(false));
        }
        function backgroundPrevious(): void {
            shell.tool.theme(shell.rotateArgs(false, ["-Previous"]));
        }
        function backgroundScreen(screen: int): void {
            shell.tool.theme(shell.rotateArgs(false, ["-Screen", String(screen)]));
        }
    }
}
