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
    // The family of the NerdiumShell logo font (its mark is U+E001).
    required property string brandFont
    // The theme's material: with one, the bar is a slab of it (PrismGlass or AuroraGlass) instead of a flat colour.
    required property Material material
    readonly property bool glass: material.active && conf.style !== "clear"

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
    background: bar.glass || conf.style === "clear" ? "transparent" : conf.style === "opaque" ? Qt.alpha(Theme.surface, 1) : Theme.surface

    content: Item {
        id: barArea

        // The light runs across the glass (the aurora flares) when the cursor comes onto the bar.
        HoverHandler {
            id: barHover
            onHoveredChanged: if (hovered) {
                barGlass.play();
                barAurora.play();
            }
        }

        PrismGlass {
            id: barGlass
            anchors.fill: parent
            visible: bar.glass && bar.material.style === "prism"
            material: bar.material
            radius: 0
            shimmerStrength: 0.55
        }

        AuroraGlass {
            id: barAurora
            anchors.fill: parent
            visible: bar.glass && bar.material.style === "aurora"
            material: bar.material
            radius: 0
            shimmerStrength: 0.78
            hovered: barHover.hovered
        }

        PanelLayout {
            id: layout
            anchors.fill: parent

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
                    // Every Windows desktop: they are made on purpose, an empty one too.
                    hideEmpty: false
                },
                // qmllint enable required
                Taskbar {
                    id: taskbar
                    visible: bar.dockHere
                    iconSize: bar.dockConf.iconSize
                    grouping: bar.dockConf.grouping
                    groupBy: bar.dockConf.groupBy
                    windowPicker: bar.dockConf.windowPicker
                    tooltip: true
                    indicator: true
                    idleOpacity: 0.55
                    dimInactive: bar.dockConf.dimInactive === true
                    // All icons lit unless dimming is on (a dot and a line mark open and front apps).
                    dimIdle: false
                    hoverPreview: bar.dockConf.previews !== false
                    dropTargets: bar.dockConf.dropFiles !== false
                    showOnlyVisible: true
                    // The icon under the cursor grows inside the bar, up to 1.5 times, as far as the
                    // bar's thickness allows.
                    magnification: bar.dockConf.magnify === false ? 1 : Math.max(1, Math.min(1.5, (bar.thickness - 4) / iconSize))
                    magnifyOrigin: Item.Center
                    // Followed over the whole bar, so the cursor can rest on the screen edge.
                    magnifyAt: {
                        if (!barHover.hovered)
                            return -1;
                        const p = taskbar.mapFromItem(barArea, barHover.point.position.x, barHover.point.position.y);
                        return taskbar.vertical ? p.y : p.x;
                    }
                    // The room up to the clock (or the end group when there is no clock), so many
                    // windows scroll instead of running under it.
                    maxLength: {
                        const v = taskbar.vertical;
                        const c = layout.centerGroup;
                        const e = layout.endGroup;
                        const s = layout.startGroup;
                        const centerLength = v ? c.height : c.width;
                        const limit = centerLength > 0 ? (v ? c.y : c.x) : (v ? e.y : e.x);
                        const here = (v ? s.y + taskbar.y : s.x + taskbar.x);
                        return Math.max(80, limit - here - 2 * Theme.groupPadding - 2 * layout.spacing - 8);
                    }
                }
            ]
            center: [
                Clock {
                    visible: bar.ind.clock
                    format: bar.conf.clockFormat
                }
            ]
            end: [
                Language {
                    visible: bar.ind.language && S.DesktopState.available
                },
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
                    tooltip: "NerdiumShell"
                    iconFont: bar.brandFont
                    icon: "\uE001"
                    onClicked: bar.menuRequested()
                },
                ControlCenter {
                    visible: bar.ind.controlCenter
                    // The NerdiumShell mark from the logo font; the panel's own buttons keep the
                    // theme's icon font.
                    extraButtons: [{
                            "id": "nerdium",
                            "glyph": "\uE001",
                            "font": bar.brandFont
                        }]
                    onExtraButtonClicked: bar.menuRequested()
                }
            ]
        }
    }
}
