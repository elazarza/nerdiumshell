// The Start button: a Windows mark drawn in the theme's accent. A click opens the Start menu,
// the same as the Windows key. Drawn with rectangles, so it needs no icon font.
//
//     StartButton { size: 14 }
import QtQuick
import waku
import waku.widgets
import waku.services

Pill {
    id: root

    property int size: 14
    property color color: Theme.accent

    tooltip: "Start"
    onClicked: opener.run()

    Item {
        anchors.verticalCenter: parent.verticalCenter
        width: root.size
        height: root.size

        Grid {
            anchors.centerIn: parent
            columns: 2
            spacing: Math.max(1, Math.round(root.size / 10))

            Repeater {
                model: 4
                Rectangle {
                    width: (root.size - Math.max(1, Math.round(root.size / 10))) / 2
                    height: width
                    radius: 1
                    color: root.color
                }
            }
        }
    }

    // Ctrl+Esc opens Start even while waku hides the Windows taskbar.
    ShellProcess {
        id: opener
        program: "powershell.exe"
        arguments: ["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command",
                    "(New-Object -ComObject WScript.Shell).SendKeys('^{ESC}')"]
        timeout: 5000
    }
}
