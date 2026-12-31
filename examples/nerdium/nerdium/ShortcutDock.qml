pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Dialogs
import waku
import waku.services as S

// A shortcut dock (one of settings.shortcuts.docks, number `slot`; Settings.qml lists their
// keys): a hidden dock for the apps, files and folders you want close at hand. There can be
// several, each at its own edge. It waits out of sight at a screen edge (`edge`; `place` is where
// along it: "start", "middle" or "end", so "start" on the left edge is the top left corner) and slides out when the cursor touches that edge there. The plus at its end adds apps
// or files (a right click on it: a folder), files dropped on the dock are added too, and the
// small cross on a shortcut under the cursor removes it. A click opens the shortcut as File
// Explorer would.
//
// Its glass is the floating dock's Dynamic Glass, clearer and lighter, with little light in it.
// It shows on the screens where its edge is an outer edge: between two screens the cursor would
// bring it out on every crossing.
Variants {
    id: dock

    required property var settings
    required property bool rebuilding
    required property Material material
    required property GlassPalette glassColors

    // Which of the docks this is.
    required property int slot

    readonly property var docks: settings.shortcutDocks()
    readonly property bool present: (settings.data.shortcuts || {}).enabled === true && slot < docks.length
    readonly property var conf: slot < docks.length ? docks[slot] : ({})
    readonly property var items: conf.items || []
    readonly property string edgeName: conf.edge || "right"
    readonly property bool vertical: edgeName === "left" || edgeName === "right"
    readonly property string place: conf.place || "middle"
    readonly property bool autoHide: conf.autoHide !== false
    readonly property int hideDelay: conf.hideDelay !== undefined ? conf.hideDelay : 700
    readonly property int iconSize: conf.iconSize || 36
    readonly property int gap: 8
    readonly property int pad: 7
    readonly property int buttonSize: iconSize + 10
    readonly property int pillThickness: buttonSize + 2 * pad
    // Around the pill, for its shadow and for the icon that grows under the cursor.
    readonly property int room: 44
    // Lighter than the main dock: the theme's background well towards white, and less of it.
    readonly property color lightBody: Qt.tint(glassColors.body, Qt.rgba(1, 1, 1, 0.42))
    readonly property color mark: 0.299 * lightBody.r + 0.587 * lightBody.g + 0.114 * lightBody.b > 0.6 ? "#1b2430" : "#ffffff"
    // Makes the app service, which brings the image://appicon provider the icons come from.
    readonly property bool iconsReady: S.AppsService.count >= 0

    // "file:///C:/a%20b.txt" or a path -> "C:\a b.txt"; "" for what is not a local file.
    function localPath(url) {
        let text = String(url);
        if (/^file:/i.test(text)) {
            text = decodeURIComponent(text.replace(/^file:\/{2,3}/i, m => m.length === 7 ? "//" : ""));
            if (!/^[A-Za-z]:/.test(text) && !text.startsWith("//"))
                return "";
        }
        text = text.replace(/\//g, "\\");
        return /^[A-Za-z]:\\/.test(text) || text.startsWith("\\\\") ? text : "";
    }

    // The file's name without its folder, and without ".lnk", ".exe" or ".url".
    function nameOf(path) {
        const name = String(path).replace(/[\\\/]+$/, "").split(/[\\\/]/).pop();
        return name.replace(/\.(lnk|exe|url)$/i, "") || String(path);
    }

    function add(urls) {
        const list = dock.items.slice();
        let changed = false;
        for (let i = 0; i < urls.length; ++i) {
            const path = dock.localPath(urls[i]);
            if (path === "" || list.some(e => e && String(e.path).toLowerCase() === path.toLowerCase()))
                continue;
            list.push({
                "path": path
            });
            changed = true;
        }
        if (changed)
            dock.settings.setShortcutDock(dock.slot, "items", list);
    }

    function remove(index) {
        const list = dock.items.slice();
        list.splice(index, 1);
        dock.settings.setShortcutDock(dock.slot, "items", list);
    }

    // The screens on which the dock's edge has no other screen beyond it.
    function outerScreens() {
        const all = ScreenList.match(["all"]);
        return all.filter(s => {
            const px = dock.edgeName === "left" ? s.x - 2 : dock.edgeName === "right" ? s.x + s.width + 1 : s.x + s.width / 2;
            const py = dock.edgeName === "top" ? s.y - 2 : dock.edgeName === "bottom" ? s.y + s.height + 1 : s.y + s.height / 2;
            return !all.some(o => o !== s && px >= o.x && px < o.x + o.width && py >= o.y && py < o.y + o.height);
        });
    }

    model: present && !rebuilding ? outerScreens() : []

    delegate: PanelWindow {
        id: win

        required property ShellScreen modelData

        // While the cursor is on the dock, a file is dragged over it or one of its dialogs is open;
        // it stays out for a moment after. `revealed` is set from here and the timer only, as in
        // FloatingDock.qml.
        readonly property bool hovering: (hover.hovered && !hoverStale) || dragOver.containsDrag || fileDialog.visible || folderDialog.visible
        // The hover says the cursor is on the dock, and the cursor is not (FloatingDock.qml).
        property bool hoverStale: false
        property bool revealed: false
        readonly property bool shown: !dock.autoHide || revealed
        onHoveringChanged: {
            if (hovering) {
                linger.stop();
                revealed = true;
            } else {
                linger.restart();
            }
        }

        screen: modelData
        anchors.left: dock.vertical ? dock.edgeName === "left" : dock.place === "start"
        anchors.right: dock.vertical ? dock.edgeName === "right" : dock.place === "end"
        anchors.top: dock.vertical ? dock.place === "start" : dock.edgeName === "top"
        anchors.bottom: dock.vertical ? dock.place === "end" : dock.edgeName === "bottom"
        color: "transparent"
        implicitWidth: dock.vertical ? dock.gap + dock.pillThickness + dock.room : Math.ceil(pill.length) + 2 * dock.room
        implicitHeight: dock.vertical ? Math.ceil(pill.length) + 2 * dock.room : dock.gap + dock.pillThickness + dock.room
        // It floats over the windows and never takes room from them.
        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        mask: Region {
            item: inputArea
        }

        Timer {
            id: linger
            interval: Math.max(1, dock.hideDelay)
            onTriggered: win.revealed = win.hovering
        }

        // Whether the cursor is on the dock, read from the system rather than from hover events.
        function cursorOnDock(): bool {
            const c = S.Shell.cursorPos();
            const p = inputArea.mapToGlobal(0, 0);
            const pad = 6;
            return c.x >= p.x - pad && c.x <= p.x + inputArea.width + pad && c.y >= p.y - pad && c.y <= p.y + inputArea.height + pad;
        }
        Timer {
            interval: 150
            repeat: true
            running: hover.hovered && win.visible
            onRunningChanged: {
                if (!running)
                    win.hoverStale = false;
            }
            onTriggered: win.hoverStale = !win.cursorOnDock()
        }

        FileDialog {
            id: fileDialog
            title: "Add to the shortcut dock"
            fileMode: FileDialog.OpenFiles
            // Where the installed apps' shortcuts are.
            currentFolder: "file:///" + S.Shell.env("ProgramData").replace(/\\/g, "/") + "/Microsoft/Windows/Start Menu/Programs"
            onAccepted: dock.add(selectedFiles)
        }
        FolderDialog {
            id: folderDialog
            title: "Add a folder to the shortcut dock"
            onAccepted: dock.add([selectedFolder])
        }

        // What takes the mouse: the pill; when hidden, a thin strip along the screen edge that
        // brings the dock back.
        Item {
            id: inputArea

            readonly property int across: win.shown ? dock.gap + dock.pillThickness + 8 : 3

            x: dock.vertical ? (dock.edgeName === "left" ? 0 : win.width - across) : pill.x
            y: dock.vertical ? pill.y : (dock.edgeName === "top" ? 0 : win.height - across)
            width: dock.vertical ? across : pill.width
            height: dock.vertical ? pill.height : across
        }

        Item {
            id: hoverArea

            anchors.fill: parent

            HoverHandler {
                id: hover
            }

            // Files dragged here from File Explorer bring the dock out, and are added on a drop.
            DropArea {
                id: dragOver
                anchors.fill: parent
                onDropped: dropEvent => {
                    if (dropEvent.hasUrls) {
                        dock.add(dropEvent.urls);
                        dropEvent.accept();
                    }
                }
            }

            Item {
                id: pill

                // Along the edge.
                readonly property real length: (dock.vertical ? content.implicitHeight : content.implicitWidth) + 2 * dock.pad
                // How far it slid out of view.
                property real slide: win.shown ? 0 : dock.gap + dock.pillThickness + 4
                readonly property int radius: Math.round(dock.iconSize * 22 / 52)

                Behavior on slide {
                    NumberAnimation {
                        duration: 150
                        easing.type: Easing.OutCubic
                    }
                }

                width: dock.vertical ? dock.pillThickness : length
                height: dock.vertical ? length : dock.pillThickness
                x: dock.vertical ? (dock.edgeName === "left" ? dock.gap - slide : win.width - dock.gap - width + slide) : Math.round((win.width - width) / 2)
                y: dock.vertical ? Math.round((win.height - height) / 2) : (dock.edgeName === "top" ? dock.gap - slide : win.height - dock.gap - height + slide)

                DynamicGlass {
                    anchors.fill: parent
                    glassColors: dock.glassColors
                    body: dock.lightBody
                    bodyOpacity: 0.34
                    radius: pill.radius
                    vertical: dock.vertical
                    motion: dock.material.overridden ? dock.material.motion : "hover"
                    hovered: win.hovering
                    shown: win.shown
                    strength: 0.16
                    strengthFar: 0.1
                }

                Grid {
                    id: content

                    anchors.centerIn: parent
                    rows: dock.vertical ? -1 : 1
                    columns: dock.vertical ? 1 : -1
                    spacing: 6

                    Repeater {
                        model: dock.items

                        Item {
                            id: entry

                            required property var modelData
                            required property int index
                            readonly property string path: entry.modelData && entry.modelData.path ? String(entry.modelData.path) : ""
                            readonly property string label: entry.modelData && entry.modelData.name ? String(entry.modelData.name) : dock.nameOf(entry.path)

                            width: dock.buttonSize
                            height: dock.buttonSize

                            Image {
                                id: picture
                                anchors.centerIn: parent
                                width: dock.iconSize
                                height: dock.iconSize
                                source: entry.path !== "" ? "image://appicon/" + encodeURIComponent(entry.path) : ""
                                sourceSize.width: Math.round(dock.iconSize * 1.25 * Screen.devicePixelRatio)
                                sourceSize.height: Math.round(dock.iconSize * 1.25 * Screen.devicePixelRatio)
                                asynchronous: true
                                smooth: true
                                scale: entryHover.hovered ? 1.22 : 1
                                transformOrigin: dock.edgeName === "top" ? Item.Top : dock.edgeName === "left" ? Item.Left : dock.edgeName === "right" ? Item.Right : Item.Bottom

                                Behavior on scale {
                                    NumberAnimation {
                                        duration: 110
                                        easing.type: Easing.OutQuad
                                    }
                                }
                            }

                            // No icon (the file is gone, or it has none): its first letter.
                            Rectangle {
                                anchors.centerIn: parent
                                visible: picture.status === Image.Error || entry.path === ""
                                width: dock.iconSize
                                height: dock.iconSize
                                radius: dock.iconSize / 4
                                color: Qt.alpha(dock.mark, 0.14)

                                Text {
                                    anchors.centerIn: parent
                                    text: entry.label.charAt(0).toUpperCase()
                                    color: dock.mark
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Math.round(dock.iconSize * 0.5)
                                    font.bold: true
                                }
                            }

                            HoverHandler {
                                id: entryHover
                            }

                            // One handler for the whole shortcut: on the cross it removes, elsewhere
                            // it opens.
                            TapHandler {
                                acceptedButtons: Qt.LeftButton
                                onTapped: eventPoint => {
                                    const p = cross.mapFromItem(entry, eventPoint.position);
                                    if (cross.visible && cross.contains(p))
                                        dock.remove(entry.index);
                                    else
                                        S.Shell.open(entry.path);
                                }
                            }

                            // Remove: a small cross at the corner away from the screen edge.
                            Rectangle {
                                id: cross
                                visible: entryHover.hovered
                                x: dock.edgeName === "right" ? -2 : parent.width - width + 2
                                y: dock.edgeName === "top" ? parent.height - height + 2 : -2
                                width: 16
                                height: 16
                                radius: 8
                                color: crossHover.hovered ? "#e5484d" : Qt.rgba(0, 0, 0, 0.6)
                                border.width: 1
                                border.color: Qt.rgba(1, 1, 1, 0.5)

                                Text {
                                    anchors.centerIn: parent
                                    text: "×"
                                    color: "#ffffff"
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                HoverHandler {
                                    id: crossHover
                                }
                            }

                            Tooltip {
                                text: entry.label
                            }
                        }
                    }

                    // Add: apps or files on a click, a folder on a right click.
                    Item {
                        id: plus

                        width: dock.buttonSize
                        height: dock.buttonSize

                        Rectangle {
                            anchors.centerIn: parent
                            width: dock.iconSize
                            height: dock.iconSize
                            radius: dock.iconSize / 4
                            color: Qt.alpha(dock.mark, plusHover.hovered ? 0.24 : 0.1)
                            border.width: 1
                            border.color: Qt.alpha(dock.mark, plusHover.hovered ? 0.7 : 0.35)

                            Rectangle {
                                anchors.centerIn: parent
                                width: Math.round(dock.iconSize * 0.42)
                                height: 2
                                radius: 1
                                color: dock.mark
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: 2
                                height: Math.round(dock.iconSize * 0.42)
                                radius: 1
                                color: dock.mark
                            }
                        }

                        HoverHandler {
                            id: plusHover
                        }

                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: fileDialog.open()
                        }
                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: folderDialog.open()
                        }

                        Tooltip {
                            text: "Add apps or files (right click: a folder). You can also drop them here."
                        }
                    }
                }
            }
        }
    }
}
