pragma ComponentBehavior: Bound
import QtQuick
import waku
import waku.widgets
import waku.services as S

// The keyboard language on the bar ("EN"), from the app in front. A click lists the installed
// keyboard layouts to pick one; a right click or the mouse wheel goes to the next one, as
// Win+Space does.
Pill {
    id: root

    // An optional glyph before the code (an icon pack's "language"), in `glyphFont`.
    property string glyph: ""
    property string glyphFont: ""
    property var layouts: []

    function reload() {
        root.layouts = S.DesktopState.keyboardLayouts();
    }

    iconFont: root.glyphFont
    icon: root.glyph
    text: S.DesktopState.keyboardLayout === "" ? "--" : S.DesktopState.keyboardLayout
    tooltip: S.DesktopState.keyboardLayoutName
    onClicked: {
        root.reload();
        popup.toggle();
    }
    onRightClicked: S.DesktopState.nextKeyboardLayout()
    onScrolled: S.DesktopState.nextKeyboardLayout()
    Component.onCompleted: root.reload()

    PopupWindow {
        id: popup

        anchor.item: root
        spacing: 2

        Text {
            leftPadding: 6
            bottomPadding: 4
            color: Qt.alpha(Theme.text, 0.6)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize - 1
            text: "Keyboard"
        }

        Repeater {
            model: root.layouts

            delegate: Rectangle {
                id: row

                required property var modelData
                readonly property bool current: modelData.id === S.DesktopState.keyboardLayoutId

                width: 290
                height: 32
                radius: 6
                color: hover.hovered ? Theme.barFillHover : row.current ? Qt.alpha(Theme.accent, 0.18) : "transparent"

                Rectangle {
                    visible: row.current
                    x: 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: 16
                    radius: 1.5
                    color: Theme.accent
                }

                Text {
                    x: 12
                    width: 34
                    anchors.verticalCenter: parent.verticalCenter
                    color: row.current ? Theme.accent : Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    font.weight: Font.DemiBold
                    text: row.modelData.shortName
                }

                Text {
                    x: 50
                    width: parent.width - 58
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize
                    text: row.modelData.displayName
                }

                HoverHandler {
                    id: hover
                }

                TapHandler {
                    onTapped: {
                        S.DesktopState.setKeyboardLayout(row.modelData.id);
                        popup.close();
                    }
                }
            }
        }
    }
}
