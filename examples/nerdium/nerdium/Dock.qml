pragma ComponentBehavior: Bound
import QtQuick
import waku
import waku.widgets

// The dock on its own: the Start button and the app icons on an island centred on its edge, used
// when settings.dock.merged is false (merged, they live in the bar).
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
    enabled: conf.visible && !conf.merged && !rebuilding
    backdrop: Backdrop.None
    background: "transparent"

    content: PanelLayout {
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
                iconSize: dock.conf.iconSize
                grouping: dock.conf.grouping
                tooltip: true
                indicator: true
                idleOpacity: 0.55
                showOnlyVisible: true
            }
        ]
    }
}
