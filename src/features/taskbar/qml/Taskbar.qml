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
// `strictFiltering` leaves out windows that cannot be minimised; `showOnlyVisible` leaves out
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
// icons stand on, Item.Bottom for a dock at the bottom). The buttons keep their size, so the strip
// does not move; leave room on the magnified side. The enlarged icons reach past the taskbar,
// where its own hover cannot follow: a dock that watches the cursor over that room too sets
// `magnifyAt` (the cursor along the strip, in the taskbar's coordinates; -1 when away). `buttonBackgrounds: false` drops the hover and
// active fills, and `indicatorDot` draws a dot under a running app instead of a bar.
//
// There is no hover preview, no peek and no drag to reorder. On a panel docked to the left or right
// edge the buttons stack top to bottom and the button in front does not widen.
Item {
    id: root

    property int iconSize: 16
    property bool tooltip: false
    property bool showOnlyVisible: false
    property bool strictFiltering: true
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
    property bool buttonBackgrounds: true
    property bool indicatorDot: false
    // Set by a dock that follows the cursor itself (see above); unset, the taskbar's own hover.
    property real magnifyAt: -2

    // Where the cursor is along the strip (root coordinates), -1 when it is away.
    readonly property real hoverAlong: magnifyAt > -2 ? magnifyAt : magnifyHover.hovered ? (vertical ? magnifyHover.point.position.y : magnifyHover.point.position.x) : -1

    HoverHandler {
        id: magnifyHover
        enabled: root.magnification > 1 && root.magnifyAt <= -2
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

        x: root.vertical || !root.overflowing ? 0 : root.arrowSize
        y: root.vertical && root.overflowing ? root.arrowSize : 0
        width: root.vertical ? root.implicitWidth : root.viewLength
        height: root.vertical ? root.viewLength : root.implicitHeight
        clip: root.overflowing
        interactive: false
        contentWidth: strip.implicitWidth
        contentHeight: strip.implicitHeight

        Strip {
            id: strip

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

                    objectName: "taskbarButton-" + model.key
                    // A magnified icon draws over its neighbours.
                    z: iconImage.scale
                    width: root.buttonBorder * 2 + sidePadding + root.iconSize + (grouped ? badge.width + 1 : 0) + endPadding
                    height: root.buttonHeight

                    Behavior on width {
                        NumberAnimation {
                            duration: 300
                            easing.type: Easing.OutCubic
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: root.buttonBackgrounds
                        radius: Math.min(root.buttonRadius, height / 2)
                        color: button.model.flashing ? Theme.warnFill : (button.model.active || button.grouped) ? Theme.barFillHover : hover.hovered ? Theme.barFillHover : "transparent"

                        Behavior on color {
                            ColorAnimation {
                                duration: 150
                            }
                        }
                    }

                    Image {
                        id: iconImage
                        x: root.buttonBorder + button.sidePadding
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.iconSize
                        height: root.iconSize
                        // The provider delivers 32 px; no sourceSize (it would shrink the icon before the
                        // device pixel ratio is applied) and mipmaps for the downscale.
                        smooth: true
                        mipmap: true
                        cache: false
                        opacity: button.model.running ? (button.model.minimized ? root.minimizedOpacity : 1) : root.idleOpacity
                        source: button.model.iconUrl
                        transformOrigin: root.magnifyOrigin
                        // 1 + (magnification - 1) on the icon under the cursor, easing off with a
                        // cosine over magnifyRange icon widths.
                        scale: {
                            if (root.magnification <= 1 || root.hoverAlong < 0)
                                return 1;
                            const c = button.mapToItem(root, button.width / 2, button.height / 2);
                            const d = Math.abs((root.vertical ? c.y : c.x) - root.hoverAlong) / (root.iconSize * root.magnifyRange);
                            return d >= 1 ? 1 : 1 + (root.magnification - 1) * Math.cos(d * Math.PI / 2);
                        }

                        Behavior on scale {
                            NumberAnimation {
                                duration: 90
                                easing.type: Easing.OutQuad
                            }
                        }
                    }

                    // A running app has a small bar under its icon, longer for the window in front.
                    Rectangle {
                        visible: root.indicator && button.model.running
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1
                        width: root.indicatorDot ? 4 : button.model.active ? 12 : 5
                        height: root.indicatorDot ? 4 : 2
                        radius: height / 2
                        color: root.indicatorDot && !button.model.active ? Theme.text : Theme.accent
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

                    Tooltip {
                        text: root.tooltip ? button.model.tooltip : ""
                    }

                    HoverHandler {
                        id: hover
                    }

                    TapHandler {
                        acceptedButtons: Qt.LeftButton
                        onTapped: {
                            if (root.windowPicker && button.model.running && button.model.windowCount > 1)
                                button.togglePicker();
                            else
                                buttons.activate(button.model.index);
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

                    // The menu is created on the first right click: a popup window with four Pills costs
                    // memory even while hidden, and most buttons are never right clicked.
                    Loader {
                        id: menuLoader
                        active: false
                        sourceComponent: menuComponent
                    }

                    function toggleMenu() {
                        menuLoader.active = true;
                        (menuLoader.item as PopupWindow).toggle();
                    }

                    // The window picker, also made on first use.
                    Loader {
                        id: pickerLoader
                        active: false
                        sourceComponent: pickerComponent
                    }

                    function togglePicker() {
                        pickerLoader.active = true;
                        (pickerLoader.item as PopupWindow).toggle();
                    }

                    Component {
                        id: pickerComponent

                        PopupWindow {
                            id: picker

                            property var windows: []
                            readonly property int cardWidth: 232
                            readonly property int cardHeight: 164

                            function reload() {
                                picker.windows = buttons.windows(button.model.index);
                                if (picker.visible && picker.windows.length === 0)
                                    picker.close();
                            }

                            objectName: "taskbarPicker"
                            anchor.item: button
                            spacing: 8
                            onVisibleChanged: if (visible)
                                reload()

                            // Titles change and icons finish loading while it is open.
                            Timer {
                                interval: 1000
                                repeat: true
                                running: picker.visible
                                onTriggered: picker.reload()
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
                                                    text: ""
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
                                    }
                                }
                            }
                        }
                    }

                    Component {
                        id: menuComponent

                        PopupWindow {
                            id: menu
                            objectName: "taskbarMenu"
                            anchor.item: button
                            spacing: 4

                            Pill {
                                objectName: "taskbarMenuOpen"
                                visible: !button.model.running
                                width: 170
                                text: "Open app"
                                onClicked: {
                                    menu.close();
                                    buttons.launch(button.model.index);
                                }
                            }

                            Pill {
                                objectName: "taskbarMenuPin"
                                width: 170
                                text: button.model.pinned ? "Unpin from taskbar" : "Pin to taskbar"
                                onClicked: {
                                    menu.close();
                                    buttons.togglePin(button.model.index);
                                }
                            }

                            Pill {
                                objectName: "taskbarMenuClose"
                                visible: button.model.running
                                width: 170
                                text: "Close window"
                                onClicked: {
                                    menu.close();
                                    buttons.closeWindow(button.model.index);
                                }
                            }

                            Pill {
                                objectName: "taskbarMenuCloseAll"
                                visible: button.model.running && button.model.windowCount > 1
                                width: 170
                                text: "Close all windows"
                                onClicked: {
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
