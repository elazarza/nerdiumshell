import QtQuick
import Quickshell.Io

// Nerdium's settings: <config home>\nerdium.json, read over the defaults below. The menu changes
// them with set(); the file is watched, so an edit by hand applies too.
QtObject {
    id: root

    required property string path

    readonly property var defaults: ({
            "bar": {
                "visible": true,
                "edge": "bottom",
                "style": "glassy",
                "thickness": 40,
                "clockFormat": "ddd d MMM   HH:mm",
                "indicators": {
                    "workspaces": true,
                    "clock": true,
                    "language": true,
                    "tray": true,
                    "media": true,
                    "wifi": true,
                    "bluetooth": true,
                    "volume": true,
                    "battery": true,
                    "cpu": true,
                    "memory": true,
                    "notifications": true,
                    "controlCenter": true,
                    "nerdium": false
                }
            },
            "dock": {
                "visible": true,
                "merged": true,
                "edge": "bottom",
                "iconSize": 18,
                "grouping": true,
                "groupBy": "app",
                "windowPicker": true,
                "showStart": true,
                // Dim every icon but the app in front (off: all icons lit; a dot marks an open app,
                // a short line the one in front).
                "dimInactive": false,
                // An app's windows as live previews while the cursor rests on its icon.
                "previews": true,
                // Files dragged onto an icon: the app's window comes up, a drop opens them with it.
                "dropFiles": true,
                // In the bar: icons grow under the cursor (the floating dock has its own switch).
                "magnify": true,
                // "panel": a strip along the edge; "floating": a macOS-style dock (FloatingDock.qml)
                "style": "panel",
                "floating": {
                    "iconSize": 40,
                    "magnify": true,
                    "autoHide": false,
                    "border": true,
                    // Dynamic Glass: clear glass in the theme's colours with light drifting through it.
                    "glass": false,
                    "hideDelay": 700,
                    "gap": 8
                }
            },
            // The shortcut docks (ShortcutDock.qml): hidden docks of your own apps, files and
            // folders, each of which slides out when the cursor touches its edge. `docks` is the
            // list of them (shortcutDocks() below reads it), each:
            //   "edge": "left", "right", "top" or "bottom"
            //   "place": where along the edge: "start" (the top, or the left), "middle" or "end"
            //   "iconSize": 36, "autoHide": true (false: it stays in view), "hideDelay": 700
            //   "items": what is on it: { "path": "C:\\...", "name": "optional" }; the plus on
            //            the dock adds to it
            // Without `docks` there is one dock, on the right edge (and a file written by 0.4.25,
            // which had one dock's keys here, keeps that dock).
            "shortcuts": {
                "enabled": false
            },
            "icons": "fluent",
            "rotation": {
                "enabled": false,
                "minutes": 30,
                "perMonitor": true,
                "shuffle": true,
                // A folder of your own (scanned recursively), "" for the theme's backgrounds.
                "folder": "",
                // Animated backgrounds (GIFs, videos) in the desktop layer, as WallRotate draws
                // them: "off", "mixed" (each screen animates with `chance`) or "always".
                "animated": {
                    "mode": "off",
                    "chance": 0.34,
                    "gifs": true,
                    "videos": true,
                    // With a folder: only files under folders of these names ([]: from anywhere).
                    "folders": ["animated"]
                },
                // Screens that take part (1-based, left to right; []: all).
                "screens": [],
                // The next rotation now, on every rotating screen.
                "hotkey": "win+ctrl+r",
                "pauseWhenCovered": true,
                "pauseOnBattery": false,
                "videoFps": 60
            },
            // The cyberspace background (Cyberspace.qml): your folders as a city of towers on the
            // primary screen's desktop; the hotkey flies into it and back.
            "cyberspace": {
                "enabled": false,
                // The folder it starts in ("": your home folder).
                "root": "",
                "fps": 30,
                "hotkey": "win+alt+c",
                "pauseOnBattery": true,
                // In flight the mouse looks around without a button held, and a crosshair points.
                "mouseLook": true
            },
            "menu": {
                "hotkey": "win+alt+space"
            },
            // On start, and after the PC wakes from sleep, install a newer release if there is one
            // (nerdium update auto; the bar restarts on the new version). Its log:
            // %LOCALAPPDATA%\Nerdium\update.log
            "update": {
                "onStart": true,
                "onWake": true
            },
            // The motion in the theme's glass (Appearance > Glass Motion): "theme" follows the
            // theme's material.json; "always", "hover" (only while the cursor is on the bar or the
            // dock) and "off" override it.
            "glass": {
                "motion": "theme"
            },
            // The theme's colours in Windows and other programs (Appearance > App Windows). Off puts
            // back what was there before.
            "apps": {
                // Dark or light mode and the accent colour.
                "windows": true,
                // Window borders and title bars, while Nerdium runs.
                "frames": true,
                "terminal": true,
                "vscode": false
            }
        })

    property var data: defaults

    // `over` laid over `base`, key by key; objects merge, everything else replaces.
    function merged(base, over) {
        if (over === null || over === undefined)
            return base;
        if (typeof over !== "object" || Array.isArray(over) || typeof base !== "object" || base === null)
            return over;
        const out = {};
        for (const k in base)
            out[k] = base[k];
        for (const k in over)
            out[k] = k in base ? merged(base[k], over[k]) : over[k];
        return out;
    }

    function get(keyPath) {
        let v = data;
        for (const k of keyPath.split(".")) {
            if (v === undefined || v === null)
                return undefined;
            v = v[k];
        }
        return v;
    }

    function set(keyPath, value) {
        const copy = JSON.parse(JSON.stringify(data));
        const keys = keyPath.split(".");
        let o = copy;
        for (let i = 0; i < keys.length - 1; ++i) {
            if (typeof o[keys[i]] !== "object" || o[keys[i]] === null)
                o[keys[i]] = {};
            o = o[keys[i]];
        }
        o[keys[keys.length - 1]] = value;
        data = copy;
        store.setText(JSON.stringify(copy, null, 2) + "\n");
    }

    // The shortcut docks, every key filled in: settings.shortcuts.docks, or the one dock that
    // 0.4.25 kept in settings.shortcuts itself.
    function shortcutDocks() {
        const conf = data.shortcuts || ({});
        const list = Array.isArray(conf.docks) ? conf.docks : [conf];
        return list.filter(d => d !== null && typeof d === "object").map(d => ({
                    "edge": ["left", "right", "top", "bottom"].indexOf(d.edge) >= 0 ? d.edge : "right",
                    "place": d.place === "start" || d.place === "end" ? d.place : "middle",
                    "iconSize": Math.max(16, Math.min(96, d.iconSize || 36)),
                    "autoHide": d.autoHide !== false,
                    "hideDelay": typeof d.hideDelay === "number" ? Math.max(0, d.hideDelay) : 700,
                    "items": Array.isArray(d.items) ? d.items : []
                }));
    }

    // Writes the list of shortcut docks after `change(list)` has altered it.
    function changeShortcutDocks(change) {
        const list = JSON.parse(JSON.stringify(shortcutDocks()));
        change(list);
        set("shortcuts.docks", list);
    }

    function setShortcutDock(index, key, value) {
        changeShortcutDocks(list => {
            if (index >= 0 && index < list.length)
                list[index][key] = value;
        });
    }

    // A new, empty dock on the first edge and place no dock has yet.
    function addShortcutDock() {
        changeShortcutDocks(list => {
            let spot = {
                "edge": "right",
                "place": "middle"
            };
            for (const place of ["middle", "start", "end"]) {
                const edge = ["right", "left", "top", "bottom"].find(e => !list.some(d => d.edge === e && d.place === place));
                if (edge !== undefined) {
                    spot = {
                        "edge": edge,
                        "place": place
                    };
                    break;
                }
            }
            list.push({
                "edge": spot.edge,
                "place": spot.place,
                "iconSize": 36,
                "autoHide": true,
                "hideDelay": 700,
                "items": []
            });
        });
    }

    function removeShortcutDock(index) {
        changeShortcutDocks(list => list.splice(index, 1));
    }

    function toggle(keyPath) {
        set(keyPath, !get(keyPath));
    }

    property FileView store: FileView {
        id: store
        path: root.path
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.data = root.merged(root.defaults, JSON.parse(text()));
            } catch (e) {
                console.warn("nerdium: nerdium.json is not valid JSON:", e);
            }
        }
        // No file (never written, or deleted to start over): the defaults.
        onLoadFailed: root.data = root.defaults
    }
}
