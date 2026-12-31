pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import waku
import waku.services as S

// The Nerdium menu: a card in the middle of the screen, in the theme's colours. Type to filter,
// Up/Down to move, Enter or a click to pick, Right to open a submenu, Left or Backspace (with an
// empty filter) to go back, Escape or a click outside to close.
//
// A page is { title, items } or { title, load(done) } for lists that come from a tool. An item is
// { label, glyph, page } (opens a submenu), { label, glyph, run } (runs; returns true to keep the
// menu open), with `checked` for the current choice, or { label, image } for apps.
Window {
    id: root

    required property var settings
    required property var icons
    required property var tool
    required property string configHome
    // Runs the background rotation with the settings and `extra` arguments (-Previous, -Screen N).
    property var rotateWith: null

    function rotate(extra) {
        if (root.rotateWith)
            root.rotateWith(extra);
    }

    signal themesRequested
    signal installThemesRequested
    signal backgroundsRequested
    signal monitorRequested
    signal cyberspaceRequested

    property var stack: []
    property string pageTitle: ""
    // The logo font; its mark stands at the start of the filter on the first page.
    property string brandFont: ""
    property var allItems: []
    property var shown: []
    property bool loading: false
    property bool wasActive: false

    readonly property int cardWidth: 340
    readonly property int rowHeight: 46
    readonly property int maxRows: 10

    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"
    visible: false

    function g(name) {
        return root.icons.g(name);
    }

    function check(on) {
        return on === true;
    }

    // ---------------------------------------------------------------- navigation

    function open(page) {
        const s = Qt.application.screens.length > 0 ? Qt.application.screens[0] : null;
        if (s) {
            x = s.virtualX;
            y = s.virtualY;
            width = s.width;
            height = s.height;
        }
        stack = [page !== undefined ? page : "main"];
        filter.text = "";
        refresh();
        wasActive = false;
        // Shown again even when it counts as open: Windows can hide or minimise it behind our back
        // (Show desktop, a reload of Explorer), and then a plain `visible = true` does nothing.
        if (visible)
            visible = false;
        visible = true;
        raise();
        requestActivate();
        S.Wallpapers.focusWindow(root);
        filter.forceActiveFocus();
    }

    function close() {
        visible = false;
    }

    function toggle(page) {
        // Only a menu that is really up (shown and in front) closes; a hidden one opens again.
        if (visible && active && visibility !== Window.Minimized)
            close();
        else
            open(page);
    }

    function push(page) {
        stack = stack.concat([page]);
        filter.text = "";
        refresh();
    }

    function back() {
        if (stack.length > 1) {
            stack = stack.slice(0, -1);
            filter.text = "";
            refresh();
        } else {
            close();
        }
    }

    function refresh() {
        const name = stack[stack.length - 1];
        const page = pages()[name];
        pageTitle = page.title;
        if (page.load !== undefined) {
            loading = true;
            allItems = [];
            applyFilter();
            const ticket = stack.length + ":" + name;
            page.load(items => {
                if (stack.length + ":" + stack[stack.length - 1] !== ticket)
                    return;
                loading = false;
                allItems = items;
                applyFilter();
            });
        } else {
            loading = false;
            allItems = page.items;
            applyFilter();
        }
    }

    // The app list is read in the background from the first time it is asked for, and again after a
    // change in the Start menu: what is on screen follows it. Asked for here, so it is there when
    // the menu opens.
    readonly property int appCount: S.AppsService.count
    onAppCountChanged: {
        if (!visible || stack[stack.length - 1] !== "apps")
            return;
        const at = list.currentIndex;
        applyFilter();
        if (at > 0 && at < shown.length)
            list.currentIndex = at;
    }
    readonly property bool waiting: loading || (stack[stack.length - 1] === "apps" && filter.text === "" && S.AppsService.loading)

    function applyFilter() {
        const name = stack[stack.length - 1];
        if (name === "apps") {
            shown = appItems(filter.text);
        } else {
            const q = filter.text.toLowerCase();
            shown = q === "" ? allItems : allItems.filter(i => i.label.toLowerCase().indexOf(q) >= 0);
        }
        list.currentIndex = shown.length > 0 ? 0 : -1;
    }

    function activate(item) {
        if (item === undefined || item === null || item.disabled === true)
            return;
        if (item.page !== undefined) {
            push(item.page);
            return;
        }
        if (item.run !== undefined) {
            const keep = item.run();
            if (keep === true)
                refresh();
            else
                close();
        }
    }

    // ---------------------------------------------------------------- helpers for pages

    function setting(path, value) {
        root.settings.set(path, value);
    }

    function choice(label, glyph, path, value) {
        return {
            "label": label,
            "glyph": glyph,
            "checked": root.settings.get(path) === value,
            "run": () => {
                root.setting(path, value);
                return true;
            }
        };
    }

    function toggleItem(label, glyph, path) {
        return {
            "label": label,
            "glyph": glyph,
            "checked": root.settings.get(path) === true,
            "run": () => {
                root.settings.toggle(path);
                return true;
            }
        };
    }

    function action(id) {
        // Restart, shut down and sign out ask the service twice: the second call runs them.
        if (!S.ControlCenter.requestAction(id))
            S.ControlCenter.requestAction(id);
    }

    function appItems(query) {
        const found = S.AppsService.search(query, 40);
        const out = [];
        for (let i = 0; i < found.length; ++i) {
            const e = found[i];
            out.push({
                "label": e.name,
                "image": "image://appicon/" + encodeURIComponent(e.id),
                "run": () => {
                    S.AppsService.launch(e.id);
                }
            });
        }
        return out;
    }

    function minutesLabel(m) {
        return m < 60 ? m + " min" : (m / 60) + (m === 60 ? " hour" : " hours");
    }

    // ---------------------------------------------------------------- pages

    function pages() {
        const s = root.settings;
        const bar = s.data.bar;
        const dock = s.data.dock;
        const dockFloat = dock.floating || ({});
        const floatingDock = !dock.merged && dock.style === "floating";
        const dockHide = dockFloat.autoHide === true || dockFloat.autoHide === "maximized" ? "maximized" : dockFloat.autoHide === "always" ? "always" : "never";
        const rot = s.data.rotation;
        const shortcuts = s.data.shortcuts || ({});
        const all = {
            "main": {
                "title": "Go",
                "items": [
                    { "label": "Apps", "glyph": g("apps"), "page": "apps" },
                    { "label": "Appearance", "glyph": g("appearance"), "page": "appearance" },
                    { "label": "Monitor", "glyph": g("monitor"), "run": () => { root.monitorRequested(); } },
                    { "label": "Trigger", "glyph": g("trigger"), "page": "trigger" },
                    { "label": "Setup", "glyph": g("setup"), "page": "setup" },
                    { "label": "Install", "glyph": g("install"), "page": "install" },
                    { "label": "Remove", "glyph": g("remove"), "page": "remove" },
                    { "label": "Update", "glyph": g("update"), "page": "update" },
                    { "label": "Learn", "glyph": g("learn"), "page": "learn" },
                    { "label": "System", "glyph": g("system"), "page": "system" }
                ]
            },
            "apps": { "title": "Apps", "items": [] },
            "appearance": {
                "title": "Appearance",
                "items": [
                    { "label": "Theme", "glyph": g("theme"), "run": () => { root.themesRequested(); } },
                    { "label": "Background", "glyph": g("background"), "run": () => { root.backgroundsRequested(); } },
                    { "label": "Background Rotation", "glyph": g("rotate"), "page": "rotation" },
                    { "label": "Cyberspace Background", "glyph": g("background"), "page": "cyberspace", "checked": (root.settings.data.cyberspace || {}).enabled === true },
                    { "label": "Font", "glyph": g("font"), "page": "font" },
                    { "label": "Icons", "glyph": g("icons"), "page": "icons" },
                    { "label": "Menu Bar", "glyph": g("bar"), "page": "bar" },
                    { "label": "Dock", "glyph": g("dock"), "page": "dock" },
                    { "label": "Shortcut Docks", "glyph": g("dock"), "page": "shortcuts", "checked": shortcuts.enabled === true },
                    { "label": "Glass Motion", "glyph": g("appearance"), "page": "glassMotion" },
                    { "label": "App Windows", "glyph": g("screens"), "page": "appWindows" }
                ]
            },
            // The theme's colours outside Nerdium. Off puts back what was there before.
            "appWindows": {
                "title": "Theme App Windows",
                "items": [
                    toggleItem("Windows Dark/Light and Accent", g("darkmode"), "apps.windows"),
                    toggleItem("Window Borders and Title Bars", g("screens"), "apps.frames"),
                    toggleItem("Windows Terminal", g("edit"), "apps.terminal"),
                    toggleItem("VS Code", g("edit"), "apps.vscode")
                ]
            },
            // The motion in a glass theme's bar and dock (Aurum Prism's sweep, Aurora Veil's drift).
            "glassMotion": {
                "title": "Glass Motion",
                "items": [
                    choice("As the Theme Sets It", g("theme"), "glass.motion", "theme"),
                    choice("Always Moving", g("appearance"), "glass.motion", "always"),
                    choice("Only on Hover", g("appearance"), "glass.motion", "hover"),
                    choice("Still", g("hide"), "glass.motion", "off")
                ]
            },
            "cyberspace": {
                "title": "Cyberspace Background",
                "items": [
                    toggleItem("Folders as a City on the Desktop", g("background"), "cyberspace.enabled"),
                    { "label": "Enter Cyberspace", "glyph": g("trigger"), "run": () => { root.cyberspaceRequested(); } },
                    choice("Smooth: 60 Frames a Second", g("timer"), "cyberspace.fps", 60),
                    choice("Normal: 30 Frames a Second", g("timer"), "cyberspace.fps", 30),
                    choice("Light: 15 Frames a Second", g("timer"), "cyberspace.fps", 15),
                    toggleItem("Pause on Battery", g("hide"), "cyberspace.pauseOnBattery"),
                    toggleItem("Mouse Looks Around Without a Click", g("trigger"), "cyberspace.mouseLook")
                ]
            },
            "rotation": {
                "title": "Background Rotation",
                "items": [
                    toggleItem("Rotate Backgrounds", g("rotate"), "rotation.enabled"),
                    { "label": "Every " + minutesLabel(rot.minutes), "glyph": g("timer"), "page": "rotationEvery" },
                    toggleItem("Different on Each Screen", g("screens"), "rotation.perMonitor"),
                    toggleItem("Shuffle", g("shuffle"), "rotation.shuffle"),
                    { "label": "Next Backgrounds", "glyph": g("reload"), "run": () => {
                            root.rotate([]);
                            return true;
                        } },
                    { "label": "Previous Backgrounds", "glyph": g("rotate"), "run": () => {
                            root.rotate(["-Previous"]);
                            return true;
                        } },
                    { "label": "Change One Screen", "glyph": g("screens"), "page": "rotationOne" },
                    { "label": "What Is on Screen", "glyph": g("background"), "run": () => { root.tool.console_(["theme", "rotate", "-Show", "-PerMonitor"]); } },
                    { "label": "Animated Backgrounds", "glyph": g("background"), "page": "rotationAnimated", "checked": (rot.animated || {}).mode !== "off" && (rot.animated || {}).mode !== undefined },
                    { "label": "Rotate Which Screens", "glyph": g("screens"), "page": "rotationScreens" },
                    { "label": rot.folder ? "Folder: " + rot.folder.split(/[\\/]/).pop() : "Folder: Theme Backgrounds", "glyph": g("folder"), "page": "rotationFolder" },
                    { "label": "Add Backgrounds…", "glyph": g("add"), "run": () => { root.tool.theme(["wallpaper", "add"]); } },
                    { "label": "Open Backgrounds Folder", "glyph": g("folder"), "run": () => { root.tool.theme(["wallpaper", "folder"]); } }
                ]
            },
            "rotationAnimated": {
                "title": "Animated Backgrounds",
                "items": [
                    choice("Off: Still Images Only", g("background"), "rotation.animated.mode", "off"),
                    choice("Mixed: Some Screens Animate", g("background"), "rotation.animated.mode", "mixed"),
                    choice("Only Animated: Every Screen", g("background"), "rotation.animated.mode", "always"),
                    toggleItem("Use GIFs", g("background"), "rotation.animated.gifs"),
                    toggleItem("Use Videos", g("background"), "rotation.animated.videos"),
                    { "label": "Only From the \"animated\" Folder", "glyph": g("folder"), "checked": ((rot.animated || {}).folders || []).length > 0, "run": () => {
                            root.setting("rotation.animated.folders", ((rot.animated || {}).folders || []).length > 0 ? [] : ["animated"]);
                            return true;
                        } },
                    toggleItem("Pause When a Window Covers the Screen", g("hide"), "rotation.pauseWhenCovered"),
                    toggleItem("Pause on Battery", g("hide"), "rotation.pauseOnBattery")
                ]
            },
            "rotationScreens": {
                "title": "Rotate Which Screens",
                "items": [{ "label": "All Screens", "glyph": g("screens"), "checked": (rot.screens || []).length === 0, "run": () => {
                            root.setting("rotation.screens", []);
                            return true;
                        } }].concat(Application.screens.map((sc, i) => ({
                            "label": "Screen " + (i + 1) + " (" + sc.width + "×" + sc.height + ")",
                            "glyph": g("screens"),
                            "checked": (rot.screens || []).length === 0 || (rot.screens || []).indexOf(i + 1) >= 0,
                            "run": () => {
                                let list = (rot.screens || []).length === 0 ? Application.screens.map((_, j) => j + 1) : rot.screens.slice();
                                const at = list.indexOf(i + 1);
                                if (at >= 0)
                                    list.splice(at, 1);
                                else
                                    list.push(i + 1);
                                list.sort((a, b) => a - b);
                                root.setting("rotation.screens", list.length === Application.screens.length ? [] : list);
                                return true;
                            }
                        })))
            },
            "rotationOne": {
                "title": "Change One Screen",
                "items": Application.screens.map((sc, i) => ({
                        "label": "Screen " + (i + 1) + " (" + sc.width + "×" + sc.height + ")",
                        "glyph": g("screens"),
                        "run": () => {
                            root.rotate(["-Screen", String(i + 1)]);
                            return true;
                        }
                    }))
            },
            "rotationFolder": {
                "title": "Backgrounds From",
                "items": [
                    { "label": "The Theme's Backgrounds", "glyph": g("theme"), "checked": !rot.folder, "run": () => {
                            root.setting("rotation.folder", "");
                            return true;
                        } },
                    { "label": "Choose a Folder…", "glyph": g("folder"), "checked": !!rot.folder, "run": () => { root.tool.nerdium(["background", "folder", "pick"]); } },
                    { "label": "Open the Folder", "glyph": g("folder"), "disabled": !rot.folder, "run": () => { S.Shell.open(rot.folder); } }
                ]
            },
            "rotationEvery": {
                "title": "Rotate Every",
                "items": [5, 15, 30, 60, 180, 720, 1440].map(m => choice(minutesLabel(m), g("timer"), "rotation.minutes", m))
            },
            "font": {
                "title": "Font",
                "items": [{ "label": "Theme Default", "glyph": g("font"), "run": () => { root.tool.theme(["font", "default"]); } }].concat(
                    Qt.fontFamilies().filter(f => f.charAt(0) !== "@" && f.indexOf("Segoe Fluent") < 0 && f.indexOf("MDL2") < 0 && f.indexOf("Symbol") < 0 && f.indexOf("Emoji") < 0).map(f => ({
                        "label": f,
                        "glyph": g("font"),
                        "checked": f === Theme.fontFamily,
                        "run": () => { root.tool.theme(["font", f]); }
                    })))
            },
            "icons": {
                "title": "Icons",
                "load": done => {
                    listPacks.callback = names => done(names.map(n => ({
                        "label": n.charAt(0).toUpperCase() + n.slice(1),
                        "glyph": g("icons"),
                        "checked": s.data.icons === n,
                        "run": () => { root.setting("icons", n); return true; }
                    })));
                    listPacks.run();
                }
            },
            "bar": {
                "title": "Menu Bar",
                "items": [
                    { "label": bar.visible ? "Hide Bar" : "Show Bar", "glyph": bar.visible ? g("hide") : g("show"), "run": () => { s.toggle("bar.visible"); return true; } },
                    { "label": "Position Bar", "glyph": g("bar"), "page": "barPosition" },
                    { "label": "Bar Background", "glyph": g("glassy"), "page": "barStyle" },
                    { "label": "Bar Size", "glyph": g("size"), "page": "barSize" },
                    { "label": "Bar Indicators", "glyph": g("clock"), "page": "indicators" }
                ]
            },
            "barPosition": {
                "title": "Position Bar",
                "items": [
                    choice("Top Bar", g("up"), "bar.edge", "top"),
                    choice("Bottom Bar", g("down"), "bar.edge", "bottom"),
                    choice("Left Bar", g("left"), "bar.edge", "left"),
                    choice("Right Bar", g("right"), "bar.edge", "right")
                ]
            },
            "barStyle": {
                "title": "Bar Background",
                "items": [
                    choice("Opaque Bar", g("opaque"), "bar.style", "opaque"),
                    choice("Glassy Bar", g("glassy"), "bar.style", "glassy"),
                    choice("Clear Bar", g("clear"), "bar.style", "clear")
                ]
            },
            "barSize": {
                "title": "Bar Size",
                "items": [
                    choice("Small", g("size"), "bar.thickness", 32),
                    choice("Medium", g("size"), "bar.thickness", 40),
                    choice("Large", g("size"), "bar.thickness", 48)
                ]
            },
            "indicators": {
                "title": "Bar Indicators",
                "items": [
                    { "label": "Clock", "glyph": g("clock"), "page": "clock", "checked": bar.indicators.clock },
                    toggleItem("Language", g("language"), "bar.indicators.language"),
                    toggleItem("Desktops", g("apps"), "bar.indicators.workspaces"),
                    toggleItem("Music", g("music"), "bar.indicators.media"),
                    toggleItem("Tray", g("chevron"), "bar.indicators.tray"),
                    toggleItem("Wi-Fi", g("link"), "bar.indicators.wifi"),
                    toggleItem("Bluetooth", g("bluetooth"), "bar.indicators.bluetooth"),
                    toggleItem("Volume", g("volume"), "bar.indicators.volume"),
                    toggleItem("Battery", g("system"), "bar.indicators.battery"),
                    toggleItem("CPU", g("cpu"), "bar.indicators.cpu"),
                    toggleItem("RAM", g("memory"), "bar.indicators.memory"),
                    toggleItem("Notifications", g("notifications"), "bar.indicators.notifications"),
                    toggleItem("Control Center", g("controlCenter"), "bar.indicators.controlCenter"),
                    toggleItem("Nerdium Button", g("nerdium"), "bar.indicators.nerdium")
                ]
            },
            "clock": {
                "title": "Clock",
                "items": [toggleItem("Show Clock", g("clock"), "bar.indicators.clock")].concat(
                    ["dddd HH:mm", "dddd h:mm AP", "dddd HH:mm:ss", "dddd h:mm:ss AP", "HH:mm", "h:mm AP", "ddd d MMM   HH:mm", "ddd d MMM   h:mm AP", "d MMM yyyy   HH:mm"].map(f => {
                        const c = choice(Qt.formatDateTime(new Date(), f).replace(/\s+/g, " "), g("clock"), "bar.clockFormat", f);
                        return c;
                    }))
            },
            "dock": {
                "title": "Dock",
                "items": [
                    { "label": dock.visible ? "Hide Dock" : "Show Dock", "glyph": dock.visible ? g("hide") : g("show"), "run": () => { s.toggle("dock.visible"); return true; } },
                    { "label": "Dock Style", "glyph": g("dock"), "page": "dockStyle" },
                    { "label": "Position Dock", "glyph": g("dock"), "page": "dockPosition", "disabled": dock.merged },
                    { "label": "Icon Size", "glyph": g("size"), "page": floatingDock ? "dockFloatSize" : "dockSize" },
                    { "label": "Magnify Icons", "glyph": g("size"), "checked": floatingDock ? dockFloat.magnify !== false : dock.merged && dock.magnify !== false, "disabled": !floatingDock && !dock.merged, "run": () => { if (floatingDock) root.setting("dock.floating.magnify", dockFloat.magnify === false); else root.setting("dock.magnify", dock.magnify === false); return true; } },
                    { "label": "Dock Border", "glyph": g("dock"), "checked": floatingDock && dockFloat.glass !== true && dockFloat.border !== false, "disabled": !floatingDock || dockFloat.glass === true, "run": () => { root.setting("dock.floating.border", dockFloat.border === false); return true; } },
                    { "label": "Hide Delay", "glyph": g("clock"), "page": "dockHideDelay", "disabled": !floatingDock || dockHide === "never" },
                    { "label": "Auto-Hide", "glyph": g("hide"), "page": "dockAutoHide", "checked": floatingDock && dockHide !== "never", "disabled": !floatingDock },
                    { "label": "Group Windows", "glyph": g("group"), "page": "dockGroup", "checked": dock.grouping },
                    toggleItem("Window Picker", g("picker"), "dock.windowPicker"),
                    { "label": "Window Previews on Hover", "glyph": g("picker"), "checked": dock.previews !== false, "run": () => { root.setting("dock.previews", dock.previews === false); return true; } },
                    { "label": "Dim Apps Not in Front", "glyph": g("hide"), "checked": dock.dimInactive === true, "run": () => { root.setting("dock.dimInactive", dock.dimInactive !== true); return true; } },
                    { "label": "Open Files Dropped on Icons", "glyph": g("folder"), "checked": dock.dropFiles !== false, "run": () => { root.setting("dock.dropFiles", dock.dropFiles === false); return true; } },
                    toggleItem("Start Button", g("start") !== "" ? g("start") : g("apps"), "dock.showStart")
                ]
            },
            "dockStyle": {
                "title": "Dock Style",
                "items": [
                    {
                        "label": "In the Bar",
                        "glyph": g("merge"),
                        "checked": dock.merged,
                        "run": () => { root.setting("dock.merged", true); return true; }
                    },
                    {
                        "label": "Panel",
                        "glyph": g("dock"),
                        "checked": !dock.merged && !floatingDock,
                        "run": () => { root.setting("dock.merged", false); root.setting("dock.style", "panel"); return true; }
                    },
                    {
                        "label": "Floating (macOS style)",
                        "glyph": g("dock"),
                        "checked": floatingDock && dockFloat.glass !== true,
                        "run": () => { root.setting("dock.merged", false); root.setting("dock.style", "floating"); root.setting("dock.floating.glass", false); return true; }
                    },
                    {
                        "label": "Dynamic Glass (floating)",
                        "glyph": g("glassy"),
                        "checked": floatingDock && dockFloat.glass === true,
                        "run": () => { root.setting("dock.merged", false); root.setting("dock.style", "floating"); root.setting("dock.floating.glass", true); return true; }
                    }
                ]
            },
            "dockAutoHide": {
                "title": "Auto-Hide",
                "items": [
                    {
                        "label": "Never",
                        "glyph": g("show"),
                        "checked": dockHide === "never",
                        "run": () => { root.setting("dock.floating.autoHide", false); return true; }
                    },
                    {
                        "label": "When a Window Is Maximized",
                        "glyph": g("hide"),
                        "checked": dockHide === "maximized",
                        "run": () => { root.setting("dock.floating.autoHide", "maximized"); return true; }
                    },
                    {
                        "label": "Always",
                        "glyph": g("hide"),
                        "checked": dockHide === "always",
                        "run": () => { root.setting("dock.floating.autoHide", "always"); return true; }
                    }
                ]
            },
            "dockHideDelay": {
                "title": "Hide Delay",
                "items": [
                    choice("Immediately", g("clock"), "dock.floating.hideDelay", 0),
                    choice("Quick (0.35 s)", g("clock"), "dock.floating.hideDelay", 350),
                    choice("Normal (0.7 s)", g("clock"), "dock.floating.hideDelay", 700),
                    choice("Slow (1.5 s)", g("clock"), "dock.floating.hideDelay", 1500)
                ]
            },
            "dockFloatSize": {
                "title": "Icon Size",
                "items": [
                    choice("Small", g("size"), "dock.floating.iconSize", 32),
                    choice("Medium", g("size"), "dock.floating.iconSize", 40),
                    choice("Large", g("size"), "dock.floating.iconSize", 48),
                    choice("Huge", g("size"), "dock.floating.iconSize", 56)
                ]
            },
            "dockGroup": {
                "title": "Group Windows",
                "items": [
                    {
                        "label": "Don't Group",
                        "glyph": g("group"),
                        "checked": !dock.grouping,
                        "run": () => { root.setting("dock.grouping", false); return true; }
                    },
                    {
                        "label": "By App",
                        "glyph": g("group"),
                        "checked": dock.grouping && dock.groupBy === "app",
                        "run": () => { root.setting("dock.grouping", true); root.setting("dock.groupBy", "app"); return true; }
                    },
                    {
                        "label": "By Program",
                        "glyph": g("group"),
                        "checked": dock.grouping && dock.groupBy === "process",
                        "run": () => { root.setting("dock.grouping", true); root.setting("dock.groupBy", "process"); return true; }
                    },
                    {
                        "label": "By App Id",
                        "glyph": g("group"),
                        "checked": dock.grouping && dock.groupBy === "id",
                        "run": () => { root.setting("dock.grouping", true); root.setting("dock.groupBy", "id"); return true; }
                    }
                ]
            },
            "dockPosition": {
                "title": "Position Dock",
                "items": [
                    choice("Top Dock", g("up"), "dock.edge", "top"),
                    choice("Bottom Dock", g("down"), "dock.edge", "bottom"),
                    choice("Left Dock", g("left"), "dock.edge", "left"),
                    choice("Right Dock", g("right"), "dock.edge", "right")
                ]
            },
            "dockSize": {
                "title": "Icon Size",
                "items": [
                    choice("Small", g("size"), "dock.iconSize", 16),
                    choice("Medium", g("size"), "dock.iconSize", 18),
                    choice("Large", g("size"), "dock.iconSize", 24),
                    choice("Huge", g("size"), "dock.iconSize", 32)
                ]
            },
            "trigger": {
                "title": "Trigger",
                "items": [
                    { "label": "Screenshot", "glyph": g("screenshot"), "run": () => { S.ControlCenter.screenshot(); } },
                    { "label": "Do Not Disturb", "glyph": g("dnd"), "run": () => { S.ControlCenter.toggleDnd(); } },
                    { "label": "Light / Dark Mode", "glyph": g("darkmode"), "run": () => { S.ControlCenter.toggleTheme(); } },
                    { "label": "Next Background", "glyph": g("background"), "run": () => { root.tool.theme(["wallpaper", "next"]); } },
                    { "label": "Reload Nerdium", "glyph": g("reload"), "run": () => { root.tool.nerdium(["reload"]); } }
                ]
            },
            "setup": {
                "title": "Setup",
                "items": [
                    { "label": "Start at Sign-in", "glyph": g("check"), "run": () => { root.tool.nerdium(["autostart", "on"]); } },
                    { "label": "Don't Start at Sign-in", "glyph": g("quit"), "run": () => { root.tool.nerdium(["autostart", "off"]); } },
                    { "label": "Open Config Folder", "glyph": g("folder"), "run": () => { S.Shell.open(root.configHome); } },
                    { "label": "Edit Bar (shell.qml)", "glyph": g("edit"), "run": () => { S.Shell.start("notepad.exe", [root.configHome + "\\shell.qml"]); } },
                    { "label": "Edit Settings (nerdium.json)", "glyph": g("edit"), "run": () => { S.Shell.start("notepad.exe", [root.configHome + "\\nerdium.json"]); } },
                    { "label": "Edit Theme Tweaks", "glyph": g("edit"), "run": () => { S.Shell.start("notepad.exe", [root.configHome + "\\theme.overrides.toml"]); } },
                    { "label": "Check the Install (doctor)", "glyph": g("setup"), "run": () => { root.tool.console_(["doctor"]); } }
                ]
            },
            "install": {
                "title": "Install",
                "items": [
                    { "label": "Theme", "glyph": g("theme"), "run": () => { root.installThemesRequested(); } },
                    { "label": "Background", "glyph": g("background"), "run": () => { root.tool.theme(["wallpaper", "add"]); } },
                    { "label": "JetBrainsMono Nerd Font", "glyph": g("font"), "run": () => { root.tool.theme(["fonts"]); } },
                    { "label": "Community Themes (search)", "glyph": g("community"), "run": () => { root.tool.console_(["theme", "search"]); } }
                ]
            },
            "remove": {
                "title": "Remove",
                "items": [
                    { "label": "Theme", "glyph": g("theme"), "page": "removeTheme" },
                    { "label": "Background", "glyph": g("background"), "page": "removeBackground" }
                ]
            },
            "removeTheme": {
                "title": "Remove Theme",
                "load": done => root.tool.json(["list"], list => done((list || []).filter(t => !t.current).map(t => ({
                    "label": t.title,
                    "glyph": g("remove"),
                    "run": () => { root.tool.theme(["remove", t.name]); }
                }))))
            },
            "removeBackground": {
                "title": "Remove Background",
                "load": done => root.tool.json(["wallpaper", "list"], w => done((w ? w.files : []).filter(f => f.extra).map(f => ({
                    "label": f.name,
                    "glyph": g("remove"),
                    "run": () => { root.tool.theme(["wallpaper", "remove", f.path]); }
                }))))
            },
            "update": {
                "title": "Update",
                "items": [
                    { "label": "Nerdium", "glyph": g("update"), "run": () => { root.tool.console_(["update"]); } },
                    { "label": "Themes", "glyph": g("theme"), "run": () => { root.tool.theme(["update"]); } },
                    toggleItem("Update When Nerdium Starts", g("update"), "update.onStart"),
                    toggleItem("Update After Sleep", g("update"), "update.onWake")
                ]
            },
            "learn": {
                "title": "Learn",
                "items": [
                    { "label": "Nerdium Manual", "glyph": g("docs"), "run": () => { S.Shell.open("https://github.com/elazarza/nerdiumshell#readme"); } },
                    { "label": "Make a Theme", "glyph": g("theme"), "run": () => { S.Shell.open("https://github.com/elazarza/nerdiumshell/blob/main/docs/community/theme-guide.md"); } },
                    { "label": "Community", "glyph": g("community"), "run": () => { S.Shell.open("https://github.com/elazarza/nerdiumshell/discussions"); } },
                    { "label": "Keyboard: " + s.data.menu.hotkey + " opens this menu", "glyph": g("keyboard"), "run": () => true },
                    { "label": "Omarchy Themes", "glyph": g("link"), "run": () => { S.Shell.open("https://omarchy.org/"); } }
                ]
            },
            "system": {
                "title": "System",
                "items": [
                    { "label": "Lock", "glyph": g("lock"), "run": () => { root.action("lock"); } },
                    { "label": "Sleep", "glyph": g("sleep"), "run": () => { root.action("sleep"); } },
                    { "label": "Sign Out", "glyph": g("signout"), "run": () => { root.action("signOut"); } },
                    { "label": "Restart", "glyph": g("restart"), "run": () => { root.action("restart"); } },
                    { "label": "Shut Down", "glyph": g("shutdown"), "run": () => { root.action("shutdown"); } },
                    { "label": "Restart Nerdium", "glyph": g("reload"), "run": () => { root.tool.nerdium(["restart"]); } },
                    { "label": "Quit Nerdium", "glyph": g("quit"), "run": () => { root.tool.nerdium(["stop"]); } }
                ]
            }
        };
        // The shortcut docks (ShortcutDock.qml): hidden docks of your own apps, files and folders.
        // A page for the list, and for each dock one page and its three pages of choices.
        const docks = s.shortcutDocks();
        const edges = { "left": "Left", "right": "Right", "top": "Top", "bottom": "Bottom" };
        const places = { "start": "Start", "middle": "Middle", "end": "End" };
        const sizes = { "28": "Small", "36": "Medium", "44": "Large", "56": "Huge" };
        const pick = (label, glyph, index, key, value) => ({
                "label": label,
                "glyph": glyph,
                "checked": docks[index][key] === value,
                "run": () => {
                    s.setShortcutDock(index, key, value);
                    return true;
                }
            });
        all["shortcuts"] = {
            "title": "Shortcut Docks",
            "items": [toggleItem("Show the Shortcut Docks", g("dock"), "shortcuts.enabled")].concat(docks.map((d, i) => ({
                        "label": "Dock " + (i + 1) + ": " + edges[d.edge] + ", " + places[d.place],
                        "glyph": g(d.edge === "top" ? "up" : d.edge === "bottom" ? "down" : d.edge),
                        "page": "shortcutDock" + i
                    }))).concat([
                {
                    "label": "Add a Dock",
                    "glyph": g("dock"),
                    "disabled": docks.length >= 12,
                    "run": () => {
                        s.addShortcutDock();
                        if (shortcuts.enabled !== true)
                            root.setting("shortcuts.enabled", true);
                        return true;
                    }
                }
            ])
        };
        docks.forEach((d, i) => {
            const name = "shortcutDock" + i;
            all[name] = {
                "title": "Dock " + (i + 1),
                "items": [
                    { "label": "Screen Edge: " + edges[d.edge], "glyph": g("dock"), "page": name + "Edge" },
                    { "label": "Place: " + places[d.place], "glyph": g("dock"), "page": name + "Place" },
                    { "label": "Icon Size" + (sizes[d.iconSize] ? ": " + sizes[d.iconSize] : ""), "glyph": g("size"), "page": name + "Size" },
                    { "label": "Hide Until Touched", "glyph": g("hide"), "checked": d.autoHide, "run": () => { s.setShortcutDock(i, "autoHide", !d.autoHide); return true; } },
                    {
                        "label": "Remove This Dock",
                        "glyph": g("remove"),
                        "run": () => {
                            // Its page goes with it: back to the list first.
                            root.stack = root.stack.slice(0, -1);
                            s.removeShortcutDock(i);
                            return true;
                        }
                    }
                ]
            };
            all[name + "Edge"] = {
                "title": "Dock " + (i + 1) + " Edge",
                "items": [pick("Left", g("left"), i, "edge", "left"), pick("Right", g("right"), i, "edge", "right"), pick("Top", g("up"), i, "edge", "top"), pick("Bottom", g("down"), i, "edge", "bottom")]
            };
            all[name + "Place"] = {
                "title": "Dock " + (i + 1) + " Place",
                "items": [pick("Start (Top or Left Corner)", g("up"), i, "place", "start"), pick("Middle", g("dock"), i, "place", "middle"), pick("End (Bottom or Right Corner)", g("down"), i, "place", "end")]
            };
            all[name + "Size"] = {
                "title": "Dock " + (i + 1) + " Icon Size",
                "items": [pick("Small", g("size"), i, "iconSize", 28), pick("Medium", g("size"), i, "iconSize", 36), pick("Large", g("size"), i, "iconSize", 44), pick("Huge", g("size"), i, "iconSize", 56)]
            };
        });
        return all;
    }

    // The icon packs installed beside Nerdium (iconpacks\*.json).
    property S.ShellProcess listPacks: S.ShellProcess {
        id: listPacks
        property var callback: null
        program: "cmd.exe"
        arguments: ["/c", "dir", "/b", "/on", (root.tool.home + "\\iconpacks\\*.json")]
        onFinished: {
            const names = listPacks.output.split(/\r?\n/).filter(l => l.trim() !== "").map(l => l.trim().replace(/\.json$/i, ""));
            if (listPacks.callback)
                listPacks.callback(names);
        }
    }

    // ---------------------------------------------------------------- the card

    onActiveChanged: {
        if (active)
            wasActive = true;
        else if (visible && wasActive)
            close();
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.close()
    }

    Rectangle {
        id: card

        anchors.centerIn: parent
        width: root.cardWidth
        height: header.height + Math.max(1, Math.min(root.maxRows, Math.max(1, root.shown.length))) * root.rowHeight + 24
        color: Qt.alpha(Theme.popupSurface, 1)
        radius: Theme.popupRadius
        border.width: 2
        border.color: Qt.alpha(Theme.accent, 0.9)

        // Clicks on the card stay on the card.
        MouseArea {
            anchors.fill: parent
        }

        Item {
            id: header

            x: 12
            y: 12
            width: parent.width - 24
            height: 44

            Text {
                id: backGlyph
                readonly property bool nested: root.stack.length > 1
                visible: nested || root.brandFont !== ""
                anchors.verticalCenter: parent.verticalCenter
                x: 8
                color: nested ? Qt.alpha(Theme.text, 0.55) : Theme.accent
                font.family: nested ? root.icons.font : root.brandFont
                font.pixelSize: nested ? 13 : 18
                text: nested ? (root.g("back") !== "" ? root.g("back") : "←") : "\uE001"

                TapHandler {
                    enabled: backGlyph.nested
                    onTapped: root.back()
                }
            }

            TextInput {
                id: filter

                anchors.verticalCenter: parent.verticalCenter
                x: backGlyph.visible ? backGlyph.x + backGlyph.width + 10 : 8
                width: parent.width - x - 8
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 1
                clip: true
                focus: true
                selectByMouse: true
                onTextChanged: root.applyFilter()

                Keys.onEscapePressed: root.close()
                Keys.onUpPressed: list.decrementCurrentIndex()
                Keys.onDownPressed: list.incrementCurrentIndex()
                Keys.onReturnPressed: root.activate(root.shown[list.currentIndex])
                Keys.onEnterPressed: root.activate(root.shown[list.currentIndex])
                Keys.onPressed: event => {
                    const item = root.shown[list.currentIndex];
                    if (event.key === Qt.Key_Right && text === "" && item !== undefined && item.page !== undefined) {
                        root.push(item.page);
                        event.accepted = true;
                    } else if ((event.key === Qt.Key_Left || event.key === Qt.Key_Backspace) && text === "" && root.stack.length > 1) {
                        root.back();
                        event.accepted = true;
                    }
                }

                Text {
                    visible: filter.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.alpha(Theme.text, 0.45)
                    font: filter.font
                    text: root.pageTitle + "…"
                }
            }
        }

        ListView {
            id: list

            x: 12
            y: header.y + header.height + 4
            width: parent.width - 24
            height: Math.min(root.maxRows, Math.max(1, root.shown.length)) * root.rowHeight
            clip: true
            model: root.shown
            boundsBehavior: Flickable.StopAtBounds
            highlightMoveDuration: 0
            currentIndex: 0
            keyNavigationWraps: true

            delegate: Rectangle {
                id: row

                required property var modelData
                required property int index
                readonly property bool selected: ListView.isCurrentItem
                readonly property bool off: modelData.disabled === true
                // The label does not fit the row.
                readonly property bool cut: label.truncated

                width: list.width
                height: root.rowHeight
                radius: Math.max(0, Theme.popupRadius - 6)
                color: selected ? Qt.alpha(Theme.text, 0.07) : "transparent"
                opacity: off ? 0.4 : 1

                Text {
                    id: glyph
                    visible: row.modelData.image === undefined
                    anchors.verticalCenter: parent.verticalCenter
                    x: 16
                    width: 20
                    horizontalAlignment: Text.AlignHCenter
                    color: row.selected ? Theme.accent : Theme.text
                    font.family: root.icons.font
                    font.pixelSize: 15
                    text: row.modelData.glyph !== undefined ? row.modelData.glyph : ""
                }

                Image {
                    visible: row.modelData.image !== undefined
                    anchors.verticalCenter: parent.verticalCenter
                    x: 14
                    width: 22
                    height: 22
                    sourceSize: Qt.size(44, 44)
                    asynchronous: true
                    source: row.modelData.image !== undefined ? row.modelData.image : ""
                }

                // The label, and its check mark right after it. A label too long for the row is cut
                // short; the mark is not, so it always shows.
                Text {
                    id: label
                    anchors.verticalCenter: parent.verticalCenter
                    x: 50
                    width: Math.min(implicitWidth, parent.width - x - 40 - (mark.visible ? mark.width : 0))
                    elide: Text.ElideRight
                    color: row.selected ? Theme.accent : Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize + 1
                    text: row.modelData.label
                }

                Text {
                    id: mark
                    visible: row.modelData.checked === true
                    anchors.verticalCenter: parent.verticalCenter
                    x: label.x + label.width
                    color: label.color
                    font: label.font
                    text: "  ✓"
                }

                Text {
                    visible: row.modelData.page !== undefined
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    color: Qt.alpha(Theme.text, 0.4)
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    text: "›"
                }

                HoverHandler {
                    onHoveredChanged: if (hovered)
                        list.currentIndex = row.index
                }

                TapHandler {
                    onTapped: root.activate(row.modelData)
                }
            }
        }

        Text {
            id: emptyNote
            visible: root.shown.length === 0
            anchors.horizontalCenter: list.horizontalCenter
            y: list.y + (root.rowHeight - height) / 2
            color: Qt.alpha(Theme.text, 0.5)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            text: root.waiting ? "Loading…" : "Nothing here"
        }
    }

    // The whole label of the row under the cursor (or chosen with the keys) when the row cut it
    // short, beside the card.
    Rectangle {
        id: fullLabel

        readonly property Item row: list.currentItem
        readonly property bool wanted: root.visible && row !== null && row.cut === true

        visible: wanted
        x: card.x + card.width + 10
        y: card.y + list.y + (row ? row.y - list.contentY : 0) + (root.rowHeight - height) / 2
        width: Math.min(fullText.implicitWidth + 24, Math.max(120, root.width - x - 16))
        height: fullText.height + 14
        radius: Math.max(0, Theme.popupRadius - 6)
        color: Qt.alpha(Theme.popupSurface, 1)
        border.width: 1
        border.color: Qt.alpha(Theme.accent, 0.7)

        Text {
            id: fullText
            anchors.centerIn: parent
            width: parent.width - 24
            wrapMode: Text.Wrap
            color: Theme.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize + 1
            text: fullLabel.row && fullLabel.row.modelData ? fullLabel.row.modelData.label + (fullLabel.row.modelData.checked === true ? "  ✓" : "") : ""
        }
    }
}
