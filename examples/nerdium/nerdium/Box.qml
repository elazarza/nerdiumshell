import QtQuick
import waku

// A btop-style box: a thin rounded border with its title set into the top edge.
Item {
    id: box

    property string title: ""
    property string note: ""
    default property alias content: inner.data

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 7
        color: "transparent"
        radius: Math.max(0, Theme.popupRadius - 4)
        border.width: 1
        border.color: Qt.alpha(Theme.accent, 0.55)
    }

    Rectangle {
        x: 12
        width: titleText.width + 12
        height: 15
        color: Qt.alpha(Theme.popupSurface, 1)

        Text {
            id: titleText
            anchors.centerIn: parent
            color: Theme.accent
            font.family: Theme.fontFamily
            font.pixelSize: Theme.smallFontSize
            font.bold: true
            text: box.title
        }
    }

    Rectangle {
        visible: box.note !== ""
        anchors.right: parent.right
        anchors.rightMargin: 12
        width: noteText.width + 12
        height: 15
        color: Qt.alpha(Theme.popupSurface, 1)

        Text {
            id: noteText
            anchors.centerIn: parent
            color: Qt.alpha(Theme.text, 0.7)
            font.family: Theme.fontFamily
            font.pixelSize: Theme.smallFontSize
            text: box.note
        }
    }

    Item {
        id: inner
        anchors.fill: parent
        anchors.topMargin: 20
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 10
    }
}
