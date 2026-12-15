pragma ComponentBehavior: Bound
import QtQuick
import waku
import waku.widgets

// The dock on its own: the Start button and the app icons on an island centred on its edge, used
// when settings.dock.merged is false and dock.style is "panel" (merged, they live in the bar;
// "floating" is FloatingDock.qml).
Panel {
    id: dock

    required property var settings
    required property var icons
    required property bool rebuilding

    signal menuRequested

    readonly property var conf: settings.data.dock

    function edgeOf(name) {
        return name === "top" ? Panel.Top : name === "left" ? Panel.Left : name === "right" ? Panel.Right : Panel.Bottom;
    }

    edge: edgeOf(conf.edge)
    thickness: conf.iconSize + 30
    exclusive: true
    enabled: conf.visible && !conf.merged && conf.style !== "floating" && !rebuilding
    backdrop: Backdrop.None
    background: "transparent"

    content: PanelLayout {
        id: layout

        centerFill: [Theme.surface]
        center: [
            StartButton {
                visible: dock.conf.showStart
                size: Math.round(dock.conf.iconSize * 0.8)
                glyph: dock.icons.g("start")
                glyphFont: dock.icons.font
                onMenuRequested: dock.menuRequested()
            },
            Taskbar {
                id: taskbar
                iconSize: dock.conf.iconSize
                grouping: dock.conf.grouping
                groupBy: dock.conf.groupBy
                windowPicker: dock.conf.windowPicker
                tooltip: true
                indicator: true
                idleOpacity: 0.55
                dimInactive: dock.conf.dimInactive === true
                // All icons lit unless dimming is on (a dot and a line mark open and front apps).
                dimIdle: false
                hoverPreview: dock.conf.previews !== false
                dropTargets: dock.conf.dropFiles !== false
                showOnlyVisible: true
                // Most of the screen edge; past that the icons scroll.
                maxLength: Math.max(120, (taskbar.vertical ? layout.height : layout.width) * 0.9 - (taskbar.vertical ? taskbar.y : taskbar.x))
            }
        ]
    }
}
