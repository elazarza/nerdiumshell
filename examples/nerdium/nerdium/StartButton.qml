pragma ComponentBehavior: Bound
import QtQuick
import waku
import waku.widgets
import waku.services

// The Start button: the icon pack's Windows glyph in the theme's accent, or a drawn four-square
// mark when the pack has none. A click opens the Start menu (as the Windows key does); a right
// click opens the Nerdium menu.
Pill {
    id: root

    property string glyph: ""
    property string glyphFont: ""
    property int size: 14
    property color markColor: Theme.accent
    readonly property int gap: Math.max(1, Math.round(size / 10))

    signal menuRequested

    tooltip: "Start (right click: Nerdium)"
    icon: glyph
    iconFont: glyphFont !== "" ? glyphFont : Theme.iconFont
    iconColor: markColor
    onClicked: opener.run()
    onRightClicked: root.menuRequested()

    Item {
        visible: root.glyph === ""
        anchors.verticalCenter: parent.verticalCenter
        width: root.size
        height: root.size

        Grid {
            anchors.centerIn: parent
            columns: 2
            spacing: root.gap

            Repeater {
                model: 4
                Rectangle {
                    width: (root.size - root.gap) / 2
                    height: width
                    radius: 1
                    color: root.markColor
                }
            }
        }
    }

    // Ctrl+Esc opens Start even while the Windows taskbar is hidden.
    ShellProcess {
        id: opener
        program: "powershell.exe"
        arguments: ["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command", "(New-Object -ComObject WScript.Shell).SendKeys('^{ESC}')"]
        timeout: 5000
    }
}
