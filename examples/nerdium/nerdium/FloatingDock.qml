pragma ComponentBehavior: Bound
import QtQuick
import waku
import waku.widgets
import waku.services

// The floating dock (settings.dock.style "floating", not merged with the bar): the Start tile and
// the app icons on a rounded pill that floats off the screen edge, as on macOS. The icons are
// large (dock.floating.iconSize), grow under the cursor (dock.floating.magnify) and a dot marks a
// running app. With dock.floating.autoHide ("maximized": while a maximised window is in front on
// its screen; "always") the dock slides away and comes back when the cursor
// touches its edge; otherwise it reserves its room, so maximised windows stop above it. dock.floating.glass makes the pill
// Dynamic Glass, as on nerdium.ipw.nz: its icons then slide aside for the one that grows.
//
// The window is wider and taller than the pill: the room around it is where magnified icons grow.
// A mask keeps that room click-through, so only the pill (and, while the cursor is on it, the room
// the icons grew into) takes the mouse.
Variants {
    id: dock

    required property var settings
    required property var icons
    required property bool rebuilding
    // The theme's material: with one, the pill is a slab of it (PrismGlass or AuroraGlass).
    required property Material material
    // The active theme's colours for the Dynamic Glass look (dock.floating.glass).
    required property GlassPalette glassColors

    signal menuRequested

    readonly property var conf: settings.data.dock
    readonly property var floating: conf.floating || ({})
    // While a divider is dragged: the size it is being dragged to (0: none); written to
    // dock.floating.iconSize when it is let go.
    property int liveIconSize: 0
    property int dragBaseSize: 0
    readonly property int iconSize: liveIconSize > 0 ? liveIconSize : (floating.iconSize || 40)

    // A divider dragged across the dock (up and down at the bottom) sizes it freely, as on macOS:
    // away from the screen edge grows it.
    function resizeFromDivider(across, finished) {
        if (dock.dragBaseSize === 0)
            dock.dragBaseSize = dock.iconSize;
        const outward = dock.edgeName === "bottom" || dock.edgeName === "right" ? -across : across;
        const size = Math.round(Math.max(16, Math.min(128, dock.dragBaseSize + outward * 0.6)));
        if (finished) {
            dock.settings.set("dock.floating.iconSize", size);
            dock.dragBaseSize = 0;
            dock.liveIconSize = 0;
        } else {
            dock.liveIconSize = size;
        }
    }
    // dock.floating.glass: the pill is Dynamic Glass (DynamicGlass.qml) in the theme's colours,
    // whatever material the theme brings.
    readonly property bool dynamicGlass: floating.glass === true
    readonly property bool plain: !dynamicGlass && !material.active
    readonly property real magnification: floating.magnify === false ? 1.0 : dynamicGlass ? 1.42 : 1.5
    // dock.floating.autoHide: false (never), "maximized" or true (only while a maximised or
    // fullscreen window is in front on that screen; the desktop or an ordinary window in front
    // shows it), or "always".
    readonly property string hideMode: floating.autoHide === true || floating.autoHide === "maximized" ? "maximized" : floating.autoHide === "always" ? "always" : "never"
    readonly property bool autoHide: hideMode !== "never"
    // dock.floating.hideDelay: how long the dock stays after the cursor leaves it, in ms (0: at once).
    readonly property int hideDelay: typeof floating.hideDelay === "number" ? Math.max(0, floating.hideDelay) : 700
    // dock.floating.border: the thin outline around the pill (default on).
    readonly property bool outline: floating.border !== false
    readonly property int gap: floating.gap !== undefined ? floating.gap : 8
    readonly property string edgeName: conf.edge || "bottom"
    readonly property bool vertical: edgeName === "left" || edgeName === "right"
    // Inside the pill, around the icons.
    readonly property int pad: 7
    readonly property int buttonSize: iconSize + 10
    readonly property int pillThickness: buttonSize + 2 * pad
    // Room for an icon at full magnification, across the edge and at both ends.
    readonly property int headroom: Math.ceil(iconSize * (magnification - 1)) + 6
    // The window's room: Dynamic Glass casts a shadow further than the icons grow (44 pixels at
    // the ends, 14 lower than the pill).
    readonly property int roomAlong: dynamicGlass ? Math.max(headroom, 44) : headroom
    // And what its neighbours slide aside for growing icons, at most: the window keeps its size
    // while the pill widens inside it.
    readonly property bool spreads: dynamicGlass && magnification > 1
    readonly property int spreadRoom: spreads ? Math.ceil(iconSize * (magnification - 1) * 2.5) + 2 : 0
    readonly property int roomAcross: dynamicGlass ? Math.max(headroom, edgeName === "top" ? 58 : vertical ? 44 : 30) : headroom

    model: conf.visible && !conf.merged && conf.style === "floating" && !rebuilding ? ScreenList.match(["all"]) : []

    delegate: PanelWindow {
        id: win

        required property ShellScreen modelData

        // While the cursor is on the dock, in one of its previews or menus, or a dragged file is
        // over it (a drag that reaches the edge brings a hidden dock out); it stays out for a
        // moment after. `revealed` is set only from here and the timer, never from a binding on
        // `hovering`: a hover that drops for a frame (a tooltip window, the mask catching up) must
        // not start the slide away, or the dock dips and comes back under the cursor.
        readonly property bool hovering: (hover.hovered && !hoverStale) || taskbar.holding || dragOver.containsDrag
        // The hover says the cursor is on the dock, and the cursor is not: Windows does not always
        // tell a masked window that the cursor left (off the dock's end, or fast), and the hover
        // would then stay on and the dock never hide.
        property bool hoverStale: false
        property bool revealed: false
        // screenFullscreen: a maximised or fullscreen window in front on this screen (the host checks
        // every half second).
        readonly property bool covered: dock.hideMode === "always" || screenFullscreen
        readonly property bool shown: !dock.autoHide || !covered || revealed
        onHoveringChanged: {
            if (hovering) {
                linger.stop();
                revealed = true;
            } else {
                linger.restart();
            }
        }

        screen: modelData
        anchors.bottom: dock.edgeName === "bottom"
        anchors.top: dock.edgeName === "top"
        anchors.left: dock.edgeName === "left"
        anchors.right: dock.edgeName === "right"
        color: "transparent"
        implicitWidth: dock.vertical ? dock.gap + dock.pillThickness + dock.roomAcross : Math.ceil(pill.length) + dock.spreadRoom + 2 * dock.roomAlong
        implicitHeight: dock.vertical ? Math.ceil(pill.length) + dock.spreadRoom + 2 * dock.roomAlong : dock.gap + dock.pillThickness + dock.roomAcross
        exclusionMode: dock.autoHide ? ExclusionMode.Ignore : ExclusionMode.Normal
        exclusiveZone: dock.autoHide ? 0 : dock.gap + dock.pillThickness
        mask: Region {
            item: inputArea
        }

        // The cursor along the dock for the icons to grow around, in the taskbar's coordinates at
        // rest and between the dock's ends; it stays where it was while they shrink back.
        property real spreadCursor: 0
        function followCursor() {
            if (!dock.spreads || !hover.hovered)
                return;
            const p = hover.point.position;
            const start = dock.vertical ? pill.y : pill.x;
            const along = Math.max(0, Math.min(pill.length, (dock.vertical ? p.y : p.x) - start));
            win.spreadCursor = pill.startEdge + along;
        }
        property real spreadStrength: dock.spreads && hover.hovered && !win.hoverStale ? 1 : 0
        Behavior on spreadStrength {
            NumberAnimation {
                duration: 110
                easing.type: Easing.OutQuad
            }
        }

        Timer {
            interval: 150
            repeat: true
            running: hover.hovered && win.visible
            onRunningChanged: {
                if (!running)
                    win.hoverStale = false;
            }
            onTriggered: win.hoverStale = !win.cursorIn(inputArea, 6)
        }

        Timer {
            id: linger
            interval: Math.max(1, dock.hideDelay)
            onTriggered: win.revealed = win.hovering || win.cursorIn(inputArea, 6)
        }

        // Whether the cursor is on `item` (pad pixels around it count), read from the system rather
        // than from hover events.
        function cursorIn(item: Item, pad: real): bool {
            const c = taskbar.cursorPos();
            const p = item.mapToGlobal(0, 0);
            return c.x >= p.x - pad && c.x <= p.x + item.width + pad && c.y >= p.y - pad && c.y <= p.y + item.height + pad;
        }

        // While the dock hides behind a maximised window, hover alone cannot be trusted to bring it
        // back: the cursor pushed against the screen edge stops moving, and the Windows taskbar
        // (auto-hide, kept hidden by waku) pops up under it for a moment there, which ends the hover
        // without a new one. So the cursor itself is checked many times a second: on the edge strip
        // it brings the dock out, and the dock goes only once the cursor has really left.
        Timer {
            interval: 30
            repeat: true
            running: dock.autoHide && win.covered && !win.hovering && win.visible
            onTriggered: {
                if (win.cursorIn(inputArea, 2)) {
                    linger.stop();
                    win.revealed = true;
                } else if (win.revealed && !linger.running) {
                    linger.restart();
                }
            }
        }

        // What takes the mouse: the pill (and the room its icons grow into while the cursor is on
        // it); when hidden, a thin strip along the screen edge that brings the dock back.
        Item {
            id: inputArea

            readonly property int across: !win.shown ? 3 : (win.hovering || win.revealed) ? dock.gap + dock.pillThickness + dock.headroom : dock.gap + dock.pillThickness

            x: dock.vertical ? (dock.edgeName === "left" ? 0 : win.width - across) : pill.x + pill.startAside
            y: dock.vertical ? pill.y + pill.startAside : (dock.edgeName === "top" ? 0 : win.height - across)
            width: dock.vertical ? across : pill.width + pill.endAside - pill.startAside
            height: dock.vertical ? pill.height + pill.endAside - pill.startAside : across
        }

        // The whole window (the mask limits it further), and the parent of the pill: Qt Quick gives the
        // hover to the item under the cursor and its parents only, so a sibling of the pill would
        // lose it whenever the cursor is on an icon, and the dock would flip between hovered and not.
        Item {
            id: hoverArea

            anchors.fill: parent

            HoverHandler {
                id: hover
                onHoveredChanged: win.followCursor()
                onPointChanged: win.followCursor()
            }

            // A file dragged from File Explorer to the edge or over the dock: the dock comes out
            // (the icons take the drop themselves; this one only watches).
            DropArea {
                id: dragOver
                anchors.fill: parent
                enabled: dock.conf.dropFiles !== false
                onDropped: dropEvent => {
                    dropEvent.accepted = false;
                }
            }

            Rectangle {
                id: pill

                // Along the edge.
                readonly property real length: (dock.vertical ? content.implicitHeight : content.implicitWidth) + 2 * dock.pad
                // Dynamic Glass: how far its ends stand from where they are at rest (whole pixels, so
                // the rim stays sharp).
                readonly property real startEdge: -(dock.vertical ? content.y + taskbar.y : content.x + taskbar.x)
                readonly property int startAside: dock.spreads ? Math.round(taskbar.spreadOffsetAt(startEdge)) : 0
                readonly property int endAside: dock.spreads ? Math.round(taskbar.spreadOffsetAt(startEdge + length)) : 0
                // How far it slid out of view (auto-hide).
                property real slide: win.shown ? 0 : dock.gap + dock.pillThickness + 4

                Behavior on slide {
                    NumberAnimation {
                        duration: 130
                        easing.type: Easing.OutCubic
                    }
                }

                width: dock.vertical ? dock.pillThickness : length
                height: dock.vertical ? length : dock.pillThickness
                x: dock.vertical ? (dock.edgeName === "left" ? dock.gap - slide : win.width - dock.gap - width + slide) : dock.dynamicGlass ? Math.round((win.width - width) / 2) : (win.width - width) / 2
                y: dock.vertical ? (dock.dynamicGlass ? Math.round((win.height - height) / 2) : (win.height - height) / 2) : (dock.edgeName === "top" ? dock.gap - slide : win.height - dock.gap - height + slide)
                radius: dock.dynamicGlass ? Math.round(dock.iconSize * 22 / 52) : Math.min(18, dock.pillThickness / 2)
                color: dock.plain ? Qt.alpha(Theme.surface, 0.86) : "transparent"
                border.color: Theme.popupBorder
                border.width: dock.outline && dock.plain ? 1 : 0

                Loader {
                    x: dock.vertical ? 0 : pill.startAside
                    y: dock.vertical ? pill.startAside : 0
                    width: pill.width + (dock.vertical ? 0 : pill.endAside - pill.startAside)
                    height: pill.height + (dock.vertical ? pill.endAside - pill.startAside : 0)
                    active: dock.dynamicGlass
                    sourceComponent: DynamicGlass {
                        glassColors: dock.glassColors
                        radius: pill.radius
                        vertical: dock.vertical
                        motion: dock.material.overridden ? dock.material.motion : "always"
                        hovered: win.hovering
                        shown: win.shown
                        // The two glass themes glow; in the others the light is a hint.
                        strength: dock.material.active ? 0.62 : 0.12
                        strengthFar: dock.material.active ? 0.4 : 0.12
                    }
                }

                PrismGlass {
                    id: prism
                    anchors.fill: parent
                    visible: !dock.dynamicGlass && dock.material.style === "prism"
                    material: dock.material
                    radius: pill.radius
                }

                AuroraGlass {
                    id: aurora
                    anchors.fill: parent
                    visible: !dock.dynamicGlass && dock.material.style === "aurora"
                    material: dock.material
                    radius: pill.radius
                    hovered: win.hovering
                }

                // The light runs across the glass (the aurora flares) when the cursor comes onto
                // the dock.
                Connections {
                    target: win
                    function onHoveringChanged() {
                        if (win.hovering) {
                            prism.play();
                            aurora.play();
                        }
                    }
                }

                Grid {
                    id: content

                    anchors.centerIn: parent
                    rows: dock.vertical ? -1 : 1
                    columns: dock.vertical ? 1 : -1
                    spacing: 6
                    verticalItemAlignment: Grid.AlignVCenter
                    horizontalItemAlignment: Grid.AlignHCenter

                    // Start: the Windows key's menu on a click, the Nerdium menu on a right click.
                    Item {
                        id: start

                        visible: dock.conf.showStart
                        // Dynamic Glass: it grows and gives way like the icons.
                        readonly property real restCentre: dock.vertical ? y + height / 2 - taskbar.y : x + width / 2 - taskbar.x
                        readonly property real aside: dock.spreads ? taskbar.spreadOffsetAt(restCentre) : 0
                        transform: Translate {
                            x: dock.vertical ? 0 : start.aside
                            y: dock.vertical ? start.aside : 0
                        }

                        width: dock.buttonSize
                        height: dock.buttonSize

                        Rectangle {
                            id: startTile
                            anchors.centerIn: parent
                            width: dock.iconSize
                            height: dock.iconSize
                            radius: dock.iconSize / 4
                            color: dock.dynamicGlass ? "transparent" : startHover.hovered ? Theme.accentFill : Qt.alpha(Theme.accent, 0.18)
                            scale: dock.spreads ? taskbar.spreadScaleAt(start.restCentre) : startHover.hovered && dock.magnification > 1 ? 1.15 : 1
                            transformOrigin: dock.edgeName === "top" ? Item.Top : dock.edgeName === "left" ? Item.Left : dock.edgeName === "right" ? Item.Right : Item.Bottom

                            Behavior on scale {
                                enabled: !dock.spreads
                                NumberAnimation {
                                    duration: 120
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: dock.icons.g("start") !== ""
                                text: dock.icons.g("start")
                                font.family: dock.icons.font !== "" ? dock.icons.font : Theme.iconFont
                                font.pixelSize: Math.round(dock.iconSize * 0.55)
                                color: Theme.accent
                            }

                            // The four squares when the icon pack has no Windows glyph.
                            Grid {
                                anchors.centerIn: parent
                                visible: dock.icons.g("start") === ""
                                columns: 2
                                spacing: 2

                                Repeater {
                                    model: 4

                                    Rectangle {
                                        width: Math.round(dock.iconSize * 0.22)
                                        height: width
                                        radius: 1
                                        color: Theme.accent
                                    }
                                }
                            }
                        }

                        Tooltip {
                            text: "Start (right click: Nerdium)"
                        }

                        HoverHandler {
                            id: startHover
                        }

                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: Shell.openStartMenu()
                        }

                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: dock.menuRequested()
                        }
                    }

                    // The line after Start: a resize handle, like the dividers (drag it up or down).
                    Item {
                        id: startLine
                        visible: start.visible
                        readonly property real aside: dock.spreads ? taskbar.spreadOffsetAt(dock.vertical ? y + height / 2 - taskbar.y : x + width / 2 - taskbar.x) : 0
                        transform: Translate {
                            x: dock.vertical ? 0 : startLine.aside
                            y: dock.vertical ? startLine.aside : 0
                        }
                        width: dock.vertical ? dock.iconSize * 0.7 : 9
                        height: dock.vertical ? 9 : dock.iconSize * 0.7

                        Rectangle {
                            anchors.centerIn: parent
                            width: dock.vertical ? parent.width : 1
                            height: dock.vertical ? 1 : parent.height
                            color: taskbar.dividerColor
                        }

                        HoverHandler {
                            cursorShape: dock.vertical ? Qt.SizeHorCursor : Qt.SizeVerCursor
                        }

                        DragHandler {
                            id: startResize
                            target: null
                            dragThreshold: 2
                            property real origin: 0
                            onActiveChanged: {
                                const c = taskbar.cursorPos();
                                const now = dock.vertical ? c.x : c.y;
                                if (active)
                                    origin = now;
                                else
                                    dock.resizeFromDivider(now - origin, true);
                            }
                            onTranslationChanged: {
                                if (!active)
                                    return;
                                const c = taskbar.cursorPos();
                                dock.resizeFromDivider((dock.vertical ? c.x : c.y) - origin, false);
                            }
                        }
                    }

                    Taskbar {
                        id: taskbar

                        iconSize: dock.iconSize
                        grouping: dock.conf.grouping
                        groupBy: dock.conf.groupBy
                        windowPicker: dock.conf.windowPicker
                        tooltip: true
                        showOnlyVisible: true
                        showCount: false
                        indicator: true
                        indicatorDot: true
                        indicatorColor: dock.dynamicGlass ? dock.glassColors.mark : Theme.text
                        activeIndicatorColor: dock.dynamicGlass ? dock.glassColors.mark : Theme.accent
                        dividerColor: dock.dynamicGlass ? Qt.alpha(dock.glassColors.mark, 0.35) : Theme.popupBorder
                        idleOpacity: 1.0
                        buttonBackgrounds: false
                        resizeFromDividers: true
                        onResizeDragged: (across, finished) => dock.resizeFromDivider(across, finished)
                        dimInactive: dock.conf.dimInactive === true
                        // All icons lit unless dimming is on (a dot and a line mark open and front apps).
                        dimIdle: false
                        hoverPreview: dock.conf.previews !== false
                        dropTargets: dock.conf.dropFiles !== false
                        buttonBorder: 0
                        buttonPadding: 5
                        activePadding: 5
                        buttonMargin: 1
                        buttonHeight: dock.buttonSize
                        magnification: dock.magnification
                        magnifyOrigin: dock.edgeName === "top" ? Item.Top : dock.edgeName === "left" ? Item.Left : dock.edgeName === "right" ? Item.Right : Item.Bottom
                        magnifySpread: dock.spreads
                        spreadCursor: win.spreadCursor
                        spreadStrength: win.spreadStrength
                        // The window's hover covers the room the icons grow into; the taskbar's own
                        // does not, so the dock tells it where the cursor is.
                        magnifyAt: {
                            if (!hover.hovered)
                                return -1;
                            const p = taskbar.mapFromItem(hoverArea, hover.point.position.x, hover.point.position.y);
                            return dock.vertical ? p.y : p.x;
                        }
                        // Most of the screen edge; past that the icons scroll.
                        maxLength: Math.max(200, (dock.vertical ? win.modelData.height : win.modelData.width) * 0.8)
                    }
                }
            }
        }
    }
}
