pragma ComponentBehavior: Bound
import QtQuick
import waku
import waku.widgets
import waku.services as S

// The bar: position, background and indicators from settings.bar (an indicator also hides itself
// when it has nothing to show, as the widget does on its own: no battery, nothing playing); with settings.dock.merged the
// dock's Start button and app icons sit at its start, as on the Windows taskbar.
Panel {
    id: bar

    required property var settings
    required property var icons
    required property bool rebuilding

    signal menuRequested

    readonly property var conf: settings.data.bar
    readonly property var ind: conf.indicators
    readonly property var dockConf: settings.data.dock
    readonly property bool dockHere: dockConf.visible && dockConf.merged
    readonly property string iconFont: icons.font

    function edgeOf(name) {
        return name === "top" ? Panel.Top : name === "left" ? Panel.Left : name === "right" ? Panel.Right : Panel.Bottom;
    }

    edge: edgeOf(conf.edge)
    thickness: conf.thickness
    exclusive: true
    enabled: conf.visible && !rebuilding
    backdrop: conf.style === "glassy" ? Backdrop.Blur : Backdrop.None
    background: conf.style === "clear" ? "transparent" : conf.style === "opaque" ? Qt.alpha(Theme.surface, 1) : Theme.surface

    content: PanelLayout {
        start: [
            StartButton {
                visible: bar.dockHere && bar.dockConf.showStart
                glyph: bar.icons.g("start")
                glyphFont: bar.iconFont
                onMenuRequested: bar.menuRequested()
            },
            // qmllint disable required
            Workspaces {
                id: workspaces
                visible: bar.ind.workspaces && S.Workspaces.connected && workspaces.monitor !== null
                hideEmpty: true
            },
            // qmllint enable required
            Taskbar {
                visible: bar.dockHere
                iconSize: bar.dockConf.iconSize
                grouping: bar.dockConf.grouping
                tooltip: true
                indicator: true
                idleOpacity: 0.55
                showOnlyVisible: true
            }
        ]
        center: [
            Clock {
                visible: bar.ind.clock
                format: bar.conf.clockFormat
            }
        ]
        end: [
            Tray {
                id: tray
                visible: bar.ind.tray && (!S.Systray.available || tray.shownPinned > 0 || (tray.showUnpinned && tray.shownUnpinned > 0))
                iconSize: 16
                unpinnedInPopup: true
            },
            Media {
                visible: bar.ind.media && S.Media.available
            },
            Wifi {
                visible: bar.ind.wifi && S.Network.available
            },
            Bluetooth {
                visible: bar.ind.bluetooth && S.Bluetooth.available
                iconFont: bar.iconFont
                iconOff: bar.icons.g("bluetooth")
                iconOn: bar.icons.g("bluetooth")
                iconConnected: bar.icons.g("bluetooth")
            },
            Volume {
                visible: bar.ind.volume && S.AudioOutput.available
                iconFont: bar.iconFont
                glyph: bar.icons.g("volume")
                mutedGlyph: bar.icons.g("volumeMuted")
            },
            Battery {
                id: battery
                visible: bar.ind.battery && battery.source.available
            },
            Cpu {
                visible: bar.ind.cpu
                iconFont: bar.iconFont
                glyph: bar.icons.g("cpu")
            },
            Memory {
                visible: bar.ind.memory
                iconFont: bar.iconFont
                glyph: bar.icons.g("memory")
            },
            Notifications {
                visible: bar.ind.notifications && S.Notifications.available
                iconFont: bar.iconFont
                glyph: bar.icons.g("notifications")
                unreadGlyph: bar.icons.g("notificationsUnread")
            },
            Pill {
                visible: bar.ind.nerdium
                tooltip: "Nerdium"
                iconFont: bar.iconFont
                icon: bar.icons.g("nerdium")
                text: bar.icons.g("nerdium") === "" ? "Nerdium" : ""
                onClicked: bar.menuRequested()
            },
            ControlCenter {
                visible: bar.ind.controlCenter
                // The panel's own buttons keep the theme's icon font (Segoe Fluent Icons).
                extraButtons: [{
                        "id": "nerdium",
                        "glyph": ""
                    }]
                onExtraButtonClicked: bar.menuRequested()
            }
        ]
    }
}
