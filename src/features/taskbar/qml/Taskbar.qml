pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import waku
import waku.services as S

// The open windows of this monitor as icon buttons, and the apps you pinned. A left click focuses
// a window, minimises it when it is already in front and restores it when it is minimised; on an
// app with several windows (`grouping`) it goes to the next window. A middle click closes the
// window. A right click opens a menu to close it, close all windows of the app and to pin or
// unpin the app. Hovering shows the window title. Pinned apps are in
// %LOCALAPPDATA%\waku\taskbar_pinned.json; a pinned app that is not running
// starts when you click it. Hidden when there is nothing to show and `hideEmpty` is set.
//
//     Taskbar { iconSize: 16; grouping: true; tooltip: true; hideEmpty: true }
//
// `strictFiltering` leaves out windows without a minimize box (off by default: the Windows taskbar
// shows them, and the Android Emulator's window is one); `showOnlyVisible` leaves out
// windows on another virtual desktop; `monitorExclusive` shows only the windows on the monitor
// of this bar. `ignoreTitles`, `ignoreClasses` and `ignoreProcesses` hide windows by exact title,
// window class and executable name. `showCount` draws the number of windows on a grouped button.
// `groupBy` says what shares a button when grouping: "id" (each app id, so every File Explorer
// folder is a button of its own), "app" (the same, with all File Explorer windows together) or
// "process" (every window of one program file).
//
// `windowPicker`: a left click on a button with several windows opens a popup above it with a live
// preview of each window (a DWM thumbnail) to pick one from, as the Windows taskbar does; a middle
// click or the close mark on a preview closes that window. Without it the click cycles.
//
// `maxLength` (0: no limit) caps the length along the panel. When the buttons need more, the strip
// scrolls: arrows at both ends and the mouse wheel move it, and the window in front scrolls into
// view. A bar gives it the room its other widgets leave (PanelLayout's startGroup, centerGroup and
// endGroup tell where they are).
//
// `magnification` (1: off) makes a dock: the icon under the cursor grows to that scale and its
// neighbours within `magnifyRange` icon widths grow less, away from `magnifyOrigin` (the side the
// icons stand on, Item.Bottom for a dock at the bottom; Item.Center grows them both ways). The buttons keep their size, so the strip
// does not move; leave room on the magnified side. The enlarged icons reach past the taskbar,
// where its own hover cannot follow: a dock that watches the cursor over that room too sets
// `magnifyAt` (the cursor along the strip, in the taskbar's coordinates; -1 when away). `buttonBackgrounds: false` drops the hover and
// active fills, and `indicatorDot` draws a dot under a running app instead of a bar.
//
// `magnifySpread` makes room for the growing icons instead: the buttons slide apart around the
// cursor. The dock sets `spreadCursor` (the cursor along the strip, in the taskbar's coordinates)
// and fades `spreadStrength` between 0 (at rest) and 1, and moves what else stands on it, its own
// ends included, by spreadOffsetAt() and spreadScaleAt(). Everything follows from the cursor and
// the places at rest, which do not change: nothing is laid out again, and nothing feeds back.
//
// `dimInactive` dims every icon but the app in front; `hoverPreview` shows an app's windows while
// the cursor rests on it; `dropTargets` takes files dragged from File Explorer (a held drag brings
// the app's window up, a drop opens the files with it). The right-click menu lists the app's
// recent files (its jump list), starts it again, pins it and closes it.
//
// There is no peek and no drag to reorder. On a panel docked to the left or right
// edge the buttons stack top to bottom and the button in front does not widen.
Item {
    id: root

    property int iconSize: 16
    property bool tooltip: false
    property bool showOnlyVisible: false
    property bool strictFiltering: false
    property bool monitorExclusive: false
    property bool hideEmpty: false
    property bool grouping: false
    property bool showCount: true
    property var ignoreTitles: []
    property var ignoreClasses: []
    property var ignoreProcesses: []
    property string groupBy: "id"
    property bool windowPicker: false
    property real maxLength: 0
    // Opacity of the icon of a window that is minimised.
    property real minimizedOpacity: 0.6
    // The size of the scroll arrows along the panel.
    property int arrowSize: 18
    // The Strip's layout, kept for code that set it on the Taskbar.
    property alias spacing: strip.spacing
    property alias leftPadding: strip.leftPadding
    property alias rightPadding: strip.rightPadding
    property alias topPadding: strip.topPadding
    property alias bottomPadding: strip.bottomPadding

    readonly property bool vertical: QsWindow.window !== null && QsWindow.window.dockVertical
    readonly property real fullLength: vertical ? strip.implicitHeight : strip.implicitWidth
    readonly property bool overflowing: maxLength > 0 && fullLength > maxLength + 0.5
    readonly property real viewLength: overflowing ? Math.max(0, maxLength - 2 * arrowSize) : fullLength
    readonly property real scrollMax: Math.max(0, fullLength - viewLength)
    readonly property real scrollPos: vertical ? view.contentY : view.contentX

    // Button box, as Python YASB's `.taskbar-widget .app-container`: `buttonPadding` is the room
    // left and right of the icon, `activePadding` the same for the window in front (the button
    // widens), `buttonBorder` the transparent border and `buttonMargin` the margin on each side,
    // so neighbouring buttons sit 2 * buttonMargin apart. Defaults give a 38 px (logical) period.
    property int buttonPadding: 8
    property real activePadding: 15.5
    property int buttonBorder: 1
    property int buttonMargin: 2
    property int buttonRadius: 12
    // The button height; Python YASB's is 27 px, one less than the other widgets.
    property int buttonHeight: 27
    // The room right of the icon on a grouped button (it holds the count), and on the grouped
    // button in front.
    property int groupedPadding: 4
    property int groupedActivePadding: 10
    // Python YASB draws no bar under a running app; set true for a small bar under the icon,
    // longer for the window in front.
    property bool indicator: false
    // Opacity of the icon of a pinned app that is not running (Python YASB does not dim it).
    property real idleOpacity: 1.0
    property real magnification: 1.0
    property real magnifyRange: 2.5
    property int magnifyOrigin: Item.Bottom
    property bool magnifySpread: false
    property real spreadCursor: 0
    property real spreadStrength: 0
    property bool buttonBackgrounds: true
    property bool indicatorDot: false
    // The mark under a running app, the one under the app in front, and the dividers.
    property color indicatorColor: indicatorDot ? Theme.text : Theme.accent
    property color activeIndicatorColor: Theme.accent
    property color dividerColor: Qt.alpha(Theme.text, 0.35)
    // Set by a dock that follows the cursor itself (see above); unset, the taskbar's own hover.
    property real magnifyAt: -2
    // One rule for every icon: full strength for the app in front and the one under the cursor,
    // `inactiveOpacity` for all the others (in the background, minimised, a pin that does not
    // run). Off: minimised windows use minimizedOpacity and idle pins idleOpacity.
    property bool dimInactive: false
    // Without dimInactive: false draws every icon at full strength; true (the default, as before)
    // dims minimised windows (minimizedOpacity) and pins that do not run (idleOpacity).
    property bool dimIdle: true
    property real inactiveOpacity: 0.5
    // Hovering a running app shows its windows (live previews, as on the Windows taskbar) after
    // `previewDelay` ms; a click on an app with several windows leaves them open.
    property bool hoverPreview: false
    property int previewDelay: 450
    // Files dragged from File Explorer: a held drag brings a running app's window up, a drop opens
    // the files with the app of the icon.
    property bool dropTargets: true
    // The popups of the buttons that are open (previews, menus): a dock that hides itself stays
    // out while one is, the cursor being in the popup rather than on the dock.
    property int openPopups: 0
    // Drop areas (icons, previews) a dragged file is over: the dock stays out for the whole drag.
    property int dragsOver: 0
    readonly property bool holding: openPopups > 0 || dragsOver > 0
    readonly property int menuWidth: 248
    // The room a divider between pinned apps takes along the strip.
    property int dividerWidth: 11
    // Drag a button (an app or a divider) along the strip to move it among the pinned apps; a
    // running app dragged among them is pinned there. A marker shows where it will go.
    property bool reorderable: true
    // A dock that can change its own size: dragging a divider across the strip (up and down on a
    // dock at the bottom) emits resizeDragged with how far the cursor went since the press, in
    // pixels and global coordinates, and `finished` true on release. The divider shows a resize
    // cursor then; without it a divider is only moved, like the icons.
    property bool resizeFromDividers: false
    signal resizeDragged(real across, bool finished)

    // The drag in progress: the row dragged (-1: none), the row it would go before and its length
    // along the strip (the room the others make).
    property int dragFrom: -1
    property int dragTo: -1
    property real dragLength: 0
    // Just dropped: the buttons keep their slid places, without animating, until the rows come back
    // in the new order, so nothing jumps.
    property bool settling: false

    // The cursor, in global logical coordinates (for a dock that measures drags on the screen).
    function cursorPos() {
        return buttons.cursorPos();
    }

    function startMove(row, length) {
        root.dragFrom = row;
        root.dragLength = length;
        root.dragTo = -1;
    }

    function finishMove() {
        const from = root.dragFrom;
        const to = root.dragTo;
        if (from < 0 || to < 0 || to === from || to === from + 1) {
            root.dragFrom = -1;
            root.dragTo = -1;
            return;
        }
        root.settling = true;
        buttons.moveTo(from, to);
        settleTimer.restart();
    }

    // The rows come back reordered (the pin file is written and read back); then the slid places
    // and the order agree, and both reset at once. A move that changed nothing ends here too.
    Timer {
        id: settleTimer
        interval: 400
        onTriggered: root.endSettle()
    }
    function endSettle() {
        settleTimer.stop();
        root.dragFrom = -1;
        root.dragTo = -1;
        Qt.callLater(() => {
            root.settling = false;
        });
    }
    Connections {
        target: buttons
        enabled: root.settling
        function onRowsMoved() {
            root.endSettle();
        }
        function onDataChanged() {
            root.endSettle();
        }
        function onModelReset() {
            root.endSettle();
        }
        function onLayoutChanged() {
            root.endSettle();
        }
        function onRowsInserted() {
            root.endSettle();
        }
        function onRowsRemoved() {
            root.endSettle();
        }
    }

    // The row a point along the strip (in the strip's coordinates) falls before: the first button
    // whose middle is past it, else the end.
    function slotAt(along) {
        for (let i = 0; i < buttonRepeater.count; ++i) {
            const item = buttonRepeater.itemAt(i);
            if (!item)
                continue;
            const middle = vertical ? item.y + item.height / 2 : item.x + item.width / 2;
            if (along < middle)
                return i;
        }
        return buttonRepeater.count;
    }

    // Where the cursor is along the strip (root coordinates), -1 when it is away.
    readonly property real hoverAlong: magnifyAt > -2 ? magnifyAt : magnifyHover.hovered ? (vertical ? magnifyHover.point.position.y : magnifyHover.point.position.x) : -1

    // With magnifySpread, from a place at rest along the strip: how large an icon there is drawn, and
    // how far it stands from that place. The icons grow by a raised cosine around the cursor, and
    // the room they need is its integral, so the point under the cursor keeps its place and the
    // dock keeps one length while the cursor travels along it.
    readonly property bool spreading: magnifySpread && magnification > 1 && spreadStrength > 0
    readonly property real spreadPitch: iconSize + 2 * (buttonBorder + buttonPadding + buttonMargin)
    readonly property real spreadReach: magnifyRange * spreadPitch
    function spreadScaleAt(along: real): real {
        const d = Math.abs(along - spreadCursor) / spreadReach;
        return !spreading || d >= 1 ? 1 : 1 + (magnification - 1) * spreadStrength * (1 + Math.cos(Math.PI * d)) / 2;
    }
    function spreadOffsetAt(along: real): real {
        if (!spreading || overflowing)
            return 0;
        const d = Math.max(-1, Math.min(1, (along - spreadCursor) / spreadReach));
        const most = iconSize * (magnification - 1) * magnifyRange / 2;
        return most * spreadStrength * (d + Math.sin(Math.PI * d) / Math.PI);
    }

    HoverHandler {
        id: magnifyHover
        enabled: !root.magnifySpread && root.magnification > 1 && root.magnifyAt <= -2
    }

    visible: !(hideEmpty && buttons.count === 0)
    implicitWidth: vertical ? strip.implicitWidth : (overflowing ? maxLength : fullLength)
    implicitHeight: vertical ? (overflowing ? maxLength : fullLength) : strip.implicitHeight

    // Scrolls by `delta` pixels along the panel, within the strip.
    function scrollBy(delta) {
        const to = Math.max(0, Math.min(scrollMax, scrollPos + delta));
        scroller.stop();
        scroller.property = vertical ? "contentY" : "contentX";
        scroller.to = to;
        scroller.start();
    }

    // Scrolls so that `item` (a button) is in view.
    function ensureVisible(item) {
        if (!overflowing || !item)
            return;
        const start = vertical ? item.y : item.x;
        const length = vertical ? item.height : item.width;
        if (start < scrollPos)
            scrollBy(start - scrollPos - buttonMargin);
        else if (start + length > scrollPos + viewLength)
            scrollBy(start + length - scrollPos - viewLength + buttonMargin);
    }

    onScrollMaxChanged: {
        if (scrollPos > scrollMax) {
            view.contentX = vertical ? 0 : scrollMax;
            view.contentY = vertical ? scrollMax : 0;
        }
    }

    NumberAnimation {
        id: scroller
        target: view
        duration: 220
        easing.type: Easing.OutCubic
    }

    WheelHandler {
        enabled: root.overflowing
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const d = event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            root.scrollBy(-d / 120 * 60);
        }
    }

    // The arrows: back at the start, forward at the end; dim when there is nothing more that way.
    component Arrow: Rectangle {
        id: arrow

        required property bool forward
        readonly property bool can: forward ? root.scrollPos < root.scrollMax - 0.5 : root.scrollPos > 0.5

        visible: root.overflowing
        width: root.vertical ? root.implicitWidth : root.arrowSize
        height: root.vertical ? root.arrowSize : root.implicitHeight
        radius: 6
        color: arrowHover.hovered && can ? Theme.barFillHover : "transparent"

        Text {
            anchors.centerIn: parent
            color: Theme.text
            opacity: arrow.can ? 0.9 : 0.25
            font.family: Theme.iconFont
            font.pixelSize: 11
            // Segoe Fluent Icons / MDL2 chevrons: down, up, right, left.
            text: root.vertical ? (arrow.forward ? "\uE70D" : "\uE70E") : (arrow.forward ? "\uE76C" : "\uE76B")
        }

        HoverHandler {
            id: arrowHover
        }

        TapHandler {
            onTapped: root.scrollBy((arrow.forward ? 1 : -1) * Math.max(40, root.viewLength * 0.7))
        }
    }

    // One line of a button's menu: a glyph (Theme.iconFont) or a picture, and the text.
    component MenuRow: Rectangle {
        id: row

        property string text: ""
        property string glyph: ""
        property string picture: ""
        signal triggered

        width: root.menuWidth
        height: 30
        radius: Math.max(4, Math.min(Theme.radius, 8))
        color: rowHover.hovered ? Theme.fillHover : "transparent"

        Item {
            id: rowIcon
            x: 8
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16

            Image {
                anchors.fill: parent
                visible: row.picture !== ""
                smooth: true
                mipmap: true
                cache: false
                source: row.picture
            }

            Text {
                anchors.centerIn: parent
                visible: row.picture === "" && row.glyph !== ""
                color: Theme.text
                opacity: 0.85
                font.family: Theme.iconFont
                font.pixelSize: 14
                text: row.glyph
            }
        }

        Text {
            x: rowIcon.x + rowIcon.width + 10
            anchors.verticalCenter: parent.verticalCenter
            width: row.width - x - 10
            color: Theme.text
            elide: Text.ElideMiddle
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            text: row.text
        }

        HoverHandler {
            id: rowHover
        }

        TapHandler {
            onTapped: row.triggered()
        }
    }

    Arrow {
        objectName: "taskbarScrollBack"
        forward: false
    }

    Arrow {
        objectName: "taskbarScrollForward"
        forward: true
        x: root.vertical ? 0 : root.implicitWidth - width
        y: root.vertical ? root.implicitHeight - height : 0
    }

    Flickable {
        id: view

        // A scrolling strip is clipped at its ends, not where a magnified icon grows.
        readonly property real grow: root.overflowing && root.magnification > 1 ? root.iconSize * (root.magnification - 1) : 0

        x: root.vertical ? -grow : root.overflowing ? root.arrowSize : 0
        y: !root.vertical ? -grow : root.overflowing ? root.arrowSize : 0
        width: root.vertical ? root.implicitWidth + 2 * grow : root.viewLength
        height: root.vertical ? root.viewLength : root.implicitHeight + 2 * grow
        clip: root.overflowing
        interactive: false
        contentWidth: strip.implicitWidth + (root.vertical ? 2 * grow : 0)
        contentHeight: strip.implicitHeight + (root.vertical ? 0 : 2 * grow)

        Strip {
            id: strip

            x: root.vertical ? view.grow : 0
            y: root.vertical ? 0 : view.grow

            spacing: 2 * root.buttonMargin
            leftPadding: root.buttonMargin
            rightPadding: root.buttonMargin
            topPadding: vertical ? root.buttonMargin : 0
            bottomPadding: vertical ? root.buttonMargin : 0

            S.TaskbarModel {
                id: buttons
                service: S.TaskbarService
                window: root.Window.window
                grouping: root.grouping
                groupBy: root.groupBy
                showOnlyVisible: root.showOnlyVisible
                strictFiltering: root.strictFiltering
                monitorExclusive: root.monitorExclusive
                ignoreTitles: root.ignoreTitles
                ignoreClasses: root.ignoreClasses
                ignoreProcesses: root.ignoreProcesses
            }

            Repeater {
                id: buttonRepeater
                model: buttons

                delegate: Item {
                    id: button

                    required property var model
                    readonly property bool grouped: root.showCount && model.windowCount > 1
                    readonly property real sidePadding: model.active && !root.vertical ? root.activePadding : root.buttonPadding
                    readonly property real endPadding: grouped ? (model.active ? root.groupedActivePadding : root.groupedPadding) : sidePadding

                    readonly property bool isActive: model.active
                    onIsActiveChanged: if (isActive)
                        Qt.callLater(root.ensureVisible, button)

                    // The cursor (or a dragged file) on the button or on the room its magnified icon
                    // grew into.
                    readonly property bool hovered: hover.hovered || drop.containsDrag
                    // Drawn at full strength: the app in front, and the one under the cursor.
                    readonly property bool lit: model.active || hovered

                    readonly property var picker: pickerLoader.item
                    readonly property bool pickerOpen: picker !== null && picker.visible
                    readonly property var menuWindow: menuLoader.item
                    readonly property bool menuOpen: menuWindow !== null && menuWindow.visible
                    // The cursor (or a drag) on the button or on its preview: the preview stays while it is.
                    readonly property bool previewHot: hover.hovered || drop.containsDrag || (picker !== null && (picker.hovered || picker.dragCards > 0))

                    objectName: "taskbarButton-" + model.key
                    // Being moved by a drag (not a divider being resized).
                    readonly property bool moving: root.dragFrom === model.index && reorder.active && reorder.mode === "move"
                    // How far this button slides aside for the one being moved: the room it frees
                    // between where it was and where it would go.
                    readonly property real shift: {
                        const from = root.dragFrom;
                        const to = root.dragTo;
                        if (from < 0 || to < 0 || model.index === from)
                            return 0;
                        const room = root.dragLength + 2 * root.buttonMargin;
                        if (from < to && model.index > from && model.index < to)
                            return -room;
                        if (to < from && model.index >= to && model.index < from)
                            return room;
                        return 0;
                    }
                    property real shown: shift
                    Behavior on shown {
                        enabled: !root.settling
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }

                    // A magnified icon draws over its neighbours; a moved one over everything.
                    z: moving ? 100 : iconImage.scale
                    transform: [
                        Translate {
                            x: root.vertical ? 0 : button.shown + button.aside
                            y: root.vertical ? button.shown + button.aside : 0
                        },
                        // The moved button follows the cursor along the strip.
                        Translate {
                            x: button.moving && !root.vertical ? reorder.translation.x : 0
                            y: button.moving && root.vertical ? reorder.translation.y : 0
                        }
                    ]
                    opacity: moving ? 0.9 : 1
                    // Where the button's middle is at rest, in the taskbar's coordinates.
                    readonly property real restCentre: root.vertical ? view.y - view.contentY + strip.y + y + height / 2 : view.x - view.contentX + strip.x + x + width / 2
                    readonly property real aside: root.spreading ? root.spreadOffsetAt(restCentre) : 0
                    width: model.divider ? root.dividerWidth : root.buttonBorder * 2 + sidePadding + root.iconSize + (grouped ? badge.width + 1 : 0) + endPadding
                    height: root.buttonHeight

                    // A divider: a thin line across the strip.
                    Rectangle {
                        objectName: "taskbarDivider"
                        visible: button.model.divider
                        anchors.centerIn: parent
                        width: root.vertical ? root.iconSize * 0.7 : 1
                        height: root.vertical ? 1 : root.iconSize * 0.7
                        color: root.dividerColor
                    }

                    Behavior on width {
                        NumberAnimation {
                            duration: 300
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: root.buttonBackgrounds && !button.model.divider
                        radius: Math.min(root.buttonRadius, height / 2)
                        // One rule everywhere: filled for the app in front and the one under the cursor.
                        color: button.model.flashing ? Theme.warnFill : button.lit ? Theme.barFillHover : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: 150
                            }
                        }
                    }

                    Image {
                        id: iconImage
                        visible: !button.model.divider
                        x: root.buttonBorder + button.sidePadding
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.iconSize
                        height: root.iconSize
                        // The provider delivers TaskbarService::kIconSize px (128): no sourceSize (it
                        // would shrink the icon before the device pixel ratio is applied) and mipmaps
                        // for the downscale, so a magnified icon stays sharp.
                        smooth: true
                        mipmap: true
                        cache: false
                        opacity: root.dimInactive ? (button.lit ? 1 : root.inactiveOpacity) : root.dimIdle ? (button.model.running ? (button.model.minimized ? root.minimizedOpacity : 1) : root.idleOpacity) : 1
                        source: button.model.iconUrl
                        transformOrigin: root.magnifyOrigin
                        // 1 + (magnification - 1) on the icon under the cursor, easing off with a
                        // cosine over magnifyRange icon widths.
                        scale: {
                            if (root.magnifySpread)
                                return root.spreadScaleAt(button.restCentre);
                            if (root.magnification <= 1 || root.hoverAlong < 0)
                                return 1;
                            const c = button.mapToItem(root, button.width / 2, button.height / 2);
                            const d = Math.abs((root.vertical ? c.y : c.x) - root.hoverAlong) / (root.iconSize * root.magnifyRange);
                            return d >= 1 ? 1 : 1 + (root.magnification - 1) * Math.cos(d * Math.PI / 2);
                        }

                        // A spreading strip follows the cursor itself.
                        Behavior on scale {
                            enabled: !root.magnifySpread
                            NumberAnimation {
                                duration: 90
                                easing.type: Easing.OutQuad
                            }
                        }

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 150
                            }
                        }

                        // No picture (it could not be had, or is still loading): a tile with the
                        // app's first letter, so a button never looks empty.
                        Rectangle {
                            objectName: "taskbarIconFallback"
                            anchors.fill: parent
                            visible: iconImage.status !== Image.Ready
                            radius: width / 4
                            color: Qt.alpha(Theme.accent, 0.25)
                            border.color: Qt.alpha(Theme.accent, 0.6)
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Math.max(8, Math.round(parent.height * 0.5))
                                font.weight: Font.DemiBold
                                text: String(button.model.title || "?").trim().charAt(0).toUpperCase()
                            }
                        }
                    }

                    // A running app has a small mark under its icon: a dot, stretched into a short
                    // rounded line (in the accent colour) for the app in front.
                    Rectangle {
                        objectName: "taskbarIndicator"
                        visible: root.indicator && button.model.running
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        width: root.indicatorDot ? (button.model.active ? 14 : 4) : button.model.active ? 12 : 5
                        height: root.indicatorDot ? 4 : 2
                        radius: height / 2
                        color: button.model.active ? root.activeIndicatorColor : root.indicatorColor

                        Behavior on width {
                            NumberAnimation {
                                duration: 160
                                easing.type: Easing.OutCubic
                            }
                        }
                    }

                    // The window count: Python's `.app-count`, a small accent badge at the top right of
                    // the icon.
                    Rectangle {
                        id: badge
                        visible: button.grouped
                        x: root.buttonBorder + button.sidePadding + root.iconSize + 1
                        y: (parent.height - root.iconSize) / 2 - 2
                        width: Math.max(6, countText.implicitWidth + 6)
                        height: 12
                        radius: 6
                        color: Theme.accent

                        Text {
                            id: countText
                            objectName: "taskbarCount"
                            anchors.centerIn: parent
                            color: Theme.onAccent
                            font.family: Theme.fontFamily
                            font.pixelSize: 9
                            font.weight: Font.DemiBold
                            text: button.model.windowCount
                        }
                    }

                    // Where the button takes the mouse and drops: the button, and the room its
                    // magnified icon grows into (away from magnifyOrigin), so a click on the top of an
                    // enlarged icon is not lost.
                    Item {
                        id: hit

                        readonly property real reach: root.magnification > 1 && root.magnifyOrigin !== Item.Center ? root.iconSize * (root.magnification - 1) : 0
                        readonly property bool acrossWidth: root.magnifyOrigin === Item.Left || root.magnifyOrigin === Item.Right
                        // A spreading strip: the room its icon was given, so no gap opens between buttons.
                        readonly property real room: root.magnifySpread && !root.overflowing && !button.model.divider ? root.iconSize * (iconImage.scale - 1) : 0

                        objectName: "taskbarHitArea"
                        x: (root.magnifyOrigin === Item.Right ? -reach : 0) - (root.vertical ? 0 : room / 2)
                        y: (root.magnifyOrigin === Item.Bottom ? -reach : 0) - (root.vertical ? room / 2 : 0)
                        width: button.width + (acrossWidth ? reach : 0) + (root.vertical ? 0 : room)
                        height: button.height + (acrossWidth ? 0 : reach) + (root.vertical ? room : 0)

                        Tooltip {
                            // A preview names the windows itself.
                            text: root.tooltip && !(root.hoverPreview && button.model.running) ? button.model.tooltip : ""
                        }

                        HoverHandler {
                            id: hover
                            // A divider resizes the dock when dragged across the strip.
                            cursorShape: button.model.divider && root.resizeFromDividers ? (root.vertical ? Qt.SizeHorCursor : Qt.SizeVerCursor) : Qt.ArrowCursor
                        }

                        TapHandler {
                            acceptedButtons: Qt.LeftButton
                            onTapped: button.leftClick()
                        }

                        // Drag to rearrange, as on the macOS dock: the button follows the cursor
                        // and the others slide aside live to make room; it lands where it is let
                        // go. A divider of a dock that resizes from dividers (resizeFromDividers)
                        // also resizes: a drag across the strip (up and down at the bottom) sizes
                        // the dock, one along it moves the divider. A click stays a click.
                        DragHandler {
                            id: reorder
                            objectName: "taskbarReorder"
                            target: null
                            enabled: root.reorderable || (button.model.divider && root.resizeFromDividers)
                            acceptedButtons: Qt.LeftButton
                            xAxis.enabled: !root.vertical || (button.model.divider && root.resizeFromDividers)
                            yAxis.enabled: root.vertical || (button.model.divider && root.resizeFromDividers)
                            dragThreshold: button.model.divider ? 3 : 8
                            // "": not decided yet; "move" or "resize".
                            property string mode: ""
                            property real origin: 0

                            onActiveChanged: {
                                if (active) {
                                    mode = "";
                                    previewWait.stop();
                                    if (button.pickerOpen)
                                        button.picker.close();
                                    const c = buttons.cursorPos();
                                    origin = root.vertical ? c.x : c.y;
                                    return;
                                }
                                if (mode === "resize") {
                                    const c = buttons.cursorPos();
                                    root.resizeDragged((root.vertical ? c.x : c.y) - origin, true);
                                } else if (mode === "move") {
                                    root.finishMove();
                                }
                                mode = "";
                            }
                            onTranslationChanged: {
                                if (!active)
                                    return;
                                const along = root.vertical ? translation.y : translation.x;
                                const across = root.vertical ? translation.x : translation.y;
                                if (mode === "") {
                                    const divider = button.model.divider && root.resizeFromDividers;
                                    if (divider && Math.abs(across) > Math.abs(along))
                                        mode = "resize";
                                    else if (root.reorderable)
                                        mode = "move";
                                    else
                                        return;
                                    if (mode === "move")
                                        root.startMove(button.model.index, root.vertical ? button.height : button.width);
                                }
                                if (mode === "resize") {
                                    const c = buttons.cursorPos();
                                    root.resizeDragged((root.vertical ? c.x : c.y) - origin, false);
                                } else {
                                    const p = hit.mapToItem(strip, centroid.position.x, centroid.position.y);
                                    root.dragTo = root.slotAt(root.vertical ? p.y : p.x);
                                }
                            }
                        }

                        TapHandler {
                            acceptedButtons: Qt.MiddleButton
                            onTapped: buttons.middleClick(button.model.index)
                        }

                        TapHandler {
                            acceptedButtons: Qt.RightButton
                            onTapped: button.toggleMenu()
                        }

                        // Files dragged from File Explorer: held over a running app, its window comes
                        // up to drop into (as on the Windows taskbar); dropped on the icon, they open
                        // with that app.
                        DropArea {
                            id: drop
                            objectName: "taskbarDropArea"
                            anchors.fill: parent
                            enabled: root.dropTargets && !button.model.divider
                            onContainsDragChanged: root.dragsOver += containsDrag ? 1 : -1
                            Component.onDestruction: {
                                if (containsDrag)
                                    root.dragsOver -= 1;
                            }
                            onEntered: drag => {
                                if (!drag.hasUrls) {
                                    drag.accepted = false;
                                    return;
                                }
                                drag.accept(Qt.CopyAction);
                                if (button.model.running)
                                    raiseTimer.restart();
                            }
                            onExited: raiseTimer.stop()
                            onDropped: dropEvent => {
                                raiseTimer.stop();
                                if (!dropEvent.hasUrls)
                                    return;
                                buttons.openFiles(button.model.index, dropEvent.urls.map(u => u.toString()));
                                dropEvent.accept(Qt.CopyAction);
                            }
                        }
                    }

                    // As on the Windows taskbar: a drag held on an app with one window brings it up; on
                    // one with several, their previews open, and a drag held on a preview brings
                    // that window up.
                    Timer {
                        id: raiseTimer
                        interval: 500
                        onTriggered: {
                            if (!drop.containsDrag)
                                return;
                            if (button.model.windowCount > 1)
                                button.openPicker();
                            else
                                buttons.raise(button.model.index);
                        }
                    }

                    function leftClick() {
                        if (button.model.divider)
                            return;
                        const several = button.model.running && button.model.windowCount > 1;
                        if (several && (root.windowPicker || root.hoverPreview)) {
                            // A second click on the icon closes the previews again.
                            if (!button.pickerOpen)
                                button.openPicker();
                            else
                                button.picker.close();
                            return;
                        }
                        previewWait.stop();
                        if (button.pickerOpen)
                            button.picker.close();
                        buttons.activate(button.model.index);
                    }

                    // Hover previews: after previewDelay ms on a running app, its windows; they go a
                    // moment after the cursor has left both the button and the preview.
                    onPreviewHotChanged: {
                        if (!root.hoverPreview)
                            return;
                        if (previewHot) {
                            previewLeave.stop();
                            // Warm the right-click menu while the cursor rests here.
                            if (hover.hovered)
                                buttons.prefetchJumpList(button.model.index);
                            // A drag opens previews through raiseTimer (only for several windows).
                            if (!pickerOpen && button.model.running && hover.hovered)
                                previewWait.restart();
                        } else {
                            previewWait.stop();
                            if (pickerOpen)
                                previewLeave.restart();
                        }
                    }

                    Timer {
                        id: previewWait
                        interval: root.previewDelay
                        onTriggered: {
                            if (button.previewHot && button.model.running && !button.menuOpen)
                                button.openPicker();
                        }
                    }

                    Timer {
                        id: previewLeave
                        interval: 300
                        onTriggered: {
                            if (!button.previewHot && button.pickerOpen)
                                button.picker.close();
                        }
                    }

                    // The menu is created on the first right click: a popup window costs memory even
                    // while hidden, and most buttons are never right clicked.
                    Loader {
                        id: menuLoader
                        active: false
                        sourceComponent: menuComponent
                    }

                    function toggleMenu() {
                        previewWait.stop();
                        if (button.pickerOpen)
                            button.picker.close();
                        menuLoader.active = true;
                        (menuLoader.item as PopupWindow).toggle();
                    }

                    // The window picker (the hover preview too), also made on first use.
                    Loader {
                        id: pickerLoader
                        active: false
                        sourceComponent: pickerComponent
                    }

                    function openPicker() {
                        pickerLoader.active = true;
                        (pickerLoader.item as PopupWindow).open();
                    }

                    Component {
                        id: pickerComponent

                        PopupWindow {
                            id: picker

                            property var windows: []
                            // Cards a dragged file is over.
                            property int dragCards: 0
                            readonly property int cardWidth: 232
                            readonly property int cardHeight: 164
                            readonly property bool hovered: pickerHover.hovered

                            function reload() {
                                const next = buttons.windows(button.model.index);
                                // The same windows: keep the cards (rebuilding them every second would
                                // drop a hover or a drag on them).
                                if (JSON.stringify(next) !== JSON.stringify(picker.windows))
                                    picker.windows = next;
                                if (picker.visible && picker.windows.length === 0)
                                    picker.close();
                            }

                            // Whether the cursor is on the icon (its hit area) or on this popup, from the
                            // cursor itself: a window that never takes the focus does not always hear the
                            // mouse leave, and a click elsewhere must close it.
                            function cursorNear() {
                                const c = buttons.cursorPos();
                                if (c.x >= picker.x && c.x < picker.x + picker.width && c.y >= picker.y && c.y < picker.y + picker.height)
                                    return true;
                                const o = hit.mapToGlobal(0, 0);
                                return c.x >= o.x && c.x < o.x + hit.width && c.y >= o.y && c.y < o.y + hit.height;
                            }
                            property int awayTicks: 0

                            objectName: "taskbarPicker"
                            anchor.item: button
                            spacing: 8
                            // A hover preview must not take the focus from the window you work in.
                            takesFocus: !root.hoverPreview
                            onVisibleChanged: {
                                root.openPopups += visible ? 1 : -1;
                                if (visible)
                                    reload();
                            }
                            Component.onDestruction: {
                                if (visible)
                                    root.openPopups -= 1;
                            }

                            // Titles change and icons finish loading while it is open.
                            Timer {
                                interval: 1000
                                repeat: true
                                running: picker.visible
                                onTriggered: picker.reload()
                            }

                            // A preview that does not take the focus closes once the cursor has been away
                            // from the icon and the preview for a moment, or when the mouse is pressed
                            // elsewhere (the cursor is away then too).
                            Timer {
                                interval: 120
                                repeat: true
                                running: picker.visible && !picker.takesFocus
                                onRunningChanged: picker.awayTicks = 0
                                onTriggered: {
                                    if (picker.cursorNear() || root.dragsOver > 0) {
                                        picker.awayTicks = 0;
                                        return;
                                    }
                                    picker.awayTicks += 1;
                                    if (picker.awayTicks >= 3)
                                        picker.close();
                                }
                            }

                            Connections {
                                target: buttons
                                enabled: picker.visible
                                function onDataChanged() {
                                    picker.reload();
                                }
                                function onRowsRemoved() {
                                    picker.reload();
                                }
                                function onRowsMoved() {
                                    picker.reload();
                                }
                            }

                            Grid {
                                columns: Math.max(1, Math.min(picker.windows.length, 4))
                                spacing: 8

                                HoverHandler {
                                    id: pickerHover
                                }

                                Repeater {
                                    model: picker.windows

                                    delegate: Rectangle {
                                        id: card

                                        required property var modelData

                                        objectName: "taskbarPickerCard"
                                        width: picker.cardWidth
                                        height: picker.cardHeight
                                        radius: Math.min(root.buttonRadius, 10)
                                        color: cardHover.hovered ? Theme.barFillHover : Qt.alpha(Theme.text, 0.04)
                                        border.width: card.modelData.active ? 2 : 1
                                        border.color: card.modelData.active ? Theme.accent : Qt.alpha(Theme.text, cardHover.hovered ? 0.25 : 0.08)

                                        Row {
                                            id: head
                                            x: 10
                                            y: 7
                                            width: parent.width - 20
                                            height: 20
                                            spacing: 6

                                            Image {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 16
                                                height: 16
                                                smooth: true
                                                mipmap: true
                                                cache: false
                                                source: card.modelData.iconUrl
                                            }

                                            Text {
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: head.width - 16 - 18 - 2 * head.spacing
                                                color: Theme.text
                                                elide: Text.ElideRight
                                                font.family: Theme.fontFamily
                                                font.pixelSize: 12
                                                text: card.modelData.title
                                            }

                                            Rectangle {
                                                objectName: "taskbarPickerClose"
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: 18
                                                height: 18
                                                radius: 9
                                                color: closeHover.hovered ? Theme.warnFill : "transparent"
                                                opacity: cardHover.hovered ? 1 : 0

                                                Text {
                                                    anchors.centerIn: parent
                                                    color: Theme.text
                                                    font.family: Theme.iconFont
                                                    font.pixelSize: 9
                                                    text: ""
                                                }

                                                HoverHandler {
                                                    id: closeHover
                                                }

                                                TapHandler {
                                                    onTapped: buttons.closeWindowHandle(card.modelData.hwnd)
                                                }
                                            }
                                        }

                                        // Under the preview: the app icon, for a window DWM has no picture of.
                                        Image {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            y: preview.y + (preview.height - height) / 2
                                            width: 40
                                            height: 40
                                            smooth: true
                                            mipmap: true
                                            cache: false
                                            opacity: 0.8
                                            source: card.modelData.iconUrl
                                        }

                                        WindowThumbnail {
                                            id: preview
                                            x: 8
                                            y: head.y + head.height + 6
                                            width: parent.width - 16
                                            height: parent.height - y - 8
                                            hwnd: card.modelData.hwnd
                                            active: picker.visible
                                        }

                                        HoverHandler {
                                            id: cardHover
                                        }

                                        TapHandler {
                                            acceptedButtons: Qt.LeftButton
                                            onTapped: {
                                                picker.close();
                                                buttons.activateWindow(card.modelData.hwnd);
                                            }
                                        }

                                        TapHandler {
                                            acceptedButtons: Qt.MiddleButton
                                            onTapped: buttons.closeWindowHandle(card.modelData.hwnd)
                                        }

                                        // A dragged file held on a preview brings that window up to
                                        // drop into; dropped here, it opens with the app.
                                        DropArea {
                                            id: cardDrop
                                            anchors.fill: parent
                                            enabled: root.dropTargets
                                            onContainsDragChanged: {
                                                root.dragsOver += containsDrag ? 1 : -1;
                                                picker.dragCards += containsDrag ? 1 : -1;
                                            }
                                            Component.onDestruction: {
                                                if (containsDrag) {
                                                    root.dragsOver -= 1;
                                                    picker.dragCards -= 1;
                                                }
                                            }
                                            onEntered: drag => {
                                                if (!drag.hasUrls) {
                                                    drag.accepted = false;
                                                    return;
                                                }
                                                drag.accept(Qt.CopyAction);
                                                cardRaise.restart();
                                            }
                                            onExited: cardRaise.stop()
                                            onDropped: dropEvent => {
                                                cardRaise.stop();
                                                if (!dropEvent.hasUrls)
                                                    return;
                                                buttons.openFiles(button.model.index, dropEvent.urls.map(u => u.toString()));
                                                dropEvent.accept(Qt.CopyAction);
                                            }
                                        }

                                        Timer {
                                            id: cardRaise
                                            interval: 400
                                            onTriggered: buttons.raiseWindow(card.modelData.hwnd)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // The right-click menu, in the theme, with what the Windows taskbar's has: the
                    // app's recent files (its jump list), the app itself (a new window), pin or
                    // unpin, and close.
                    Component {
                        id: menuComponent

                        PopupWindow {
                            id: menu

                            // The jump list: [{ title, items: [{ title, key, document, separator }] }].
                            property var sections: []
                            property string appName: ""

                            // What is known now; a fresh read (in the background) fills it in.
                            function fill() {
                                if (button.model.divider) {
                                    menu.sections = [];
                                    return;
                                }
                                menu.sections = buttons.jumpList(button.model.index, 8);
                                menu.appName = buttons.appName(button.model.index);
                            }

                            Connections {
                                target: buttons
                                enabled: menu.visible
                                function onJumpListChanged(row) {
                                    if (row === button.model.index)
                                        menu.fill();
                                }
                            }

                            objectName: "taskbarMenu"
                            anchor.item: button
                            padding: 6
                            spacing: 2
                            onVisibleChanged: {
                                root.openPopups += visible ? 1 : -1;
                                if (visible)
                                    menu.fill();
                            }
                            Component.onDestruction: {
                                if (visible)
                                    root.openPopups -= 1;
                            }

                            Repeater {
                                model: menu.sections

                                delegate: Column {
                                    id: section

                                    required property var modelData

                                    objectName: "taskbarMenuSection"
                                    spacing: 2

                                    Text {
                                        objectName: "taskbarMenuSectionTitle"
                                        leftPadding: 8
                                        topPadding: 4
                                        bottomPadding: 2
                                        color: Theme.text
                                        opacity: 0.6
                                        font.family: Theme.fontFamily
                                        font.pixelSize: Theme.smallFontSize
                                        font.weight: Font.DemiBold
                                        text: section.modelData.title
                                    }

                                    Repeater {
                                        model: section.modelData.items

                                        delegate: Item {
                                            id: entry

                                            required property var modelData

                                            width: root.menuWidth
                                            height: entry.modelData.separator ? 9 : 30

                                            Rectangle {
                                                visible: entry.modelData.separator
                                                anchors.centerIn: parent
                                                width: parent.width - 16
                                                height: 1
                                                color: Theme.popupBorder
                                            }

                                            MenuRow {
                                                objectName: "taskbarMenuJumpItem"
                                                visible: !entry.modelData.separator
                                                                // A document, or a task: the app's picture, as Windows draws most.
                                                glyph: "\uE8A5"
                                                picture: entry.modelData.document ? "" : button.model.iconUrl
                                                text: entry.modelData.title
                                                onTriggered: {
                                                    menu.close();
                                                    buttons.runJumpItem(button.model.index, entry.modelData.key);
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                visible: menu.sections.length > 0
                                width: root.menuWidth
                                height: 1
                                color: Theme.popupBorder
                            }

                            MenuRow {
                                objectName: "taskbarMenuRemoveDivider"
                                visible: button.model.divider
                                glyph: "\uE738"
                                text: "Remove divider"
                                onTriggered: {
                                    menu.close();
                                    buttons.removeDivider(button.model.index);
                                }
                            }

                            MenuRow {
                                objectName: "taskbarMenuOpen"
                                visible: !button.model.divider
                                picture: button.model.iconUrl
                                text: menu.appName !== "" ? menu.appName : button.model.title
                                onTriggered: {
                                    menu.close();
                                    buttons.launchNew(button.model.index);
                                }
                            }

                            MenuRow {
                                objectName: "taskbarMenuDivider"
                                visible: !button.model.divider
                                glyph: "\uE76F"
                                text: "Add divider after"
                                onTriggered: {
                                    menu.close();
                                    buttons.addDivider(button.model.index);
                                }
                            }

                            MenuRow {
                                objectName: "taskbarMenuPin"
                                visible: !button.model.divider
                                glyph: button.model.pinned ? "" : ""
                                text: button.model.pinned ? "Unpin from taskbar" : "Pin to taskbar"
                                onTriggered: {
                                    menu.close();
                                    buttons.togglePin(button.model.index);
                                }
                            }

                            MenuRow {
                                objectName: "taskbarMenuClose"
                                visible: button.model.running && button.model.windowCount <= 1
                                glyph: ""
                                text: "Close window"
                                onTriggered: {
                                    menu.close();
                                    buttons.closeWindow(button.model.index);
                                }
                            }

                            MenuRow {
                                objectName: "taskbarMenuCloseAll"
                                visible: button.model.running && button.model.windowCount > 1
                                glyph: ""
                                text: "Close all windows"
                                onTriggered: {
                                    menu.close();
                                    buttons.closeAll(button.model.index);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
