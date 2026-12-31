pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import waku
import waku.widgets
import waku.services as S

// The cyberspace background (settings.cyberspace): your folders as a city of towers on the
// primary screen's desktop, each file a lit drawer on its folder's tower (S.CyberScene). Two
// states:
//
// - On the desktop it is a live wallpaper, in the desktop layer (above the still wallpaper, below
//   the desktop icons): the camera drifts by itself, and it stops while nobody can see it (a
//   window covers the screen, the session is locked, the display is off, a fullscreen app runs,
//   or the PC is on battery). The desktop icons are above that layer and take the mouse, so it
//   cannot be steered there.
// - Flight mode (fly(): Win+Alt+C, or Enter Cyberspace in the Nerdium menu) brings the same scene
//   to the front in a window of its own, which has the keyboard and the mouse. Escape, or going to
//   another window, puts it back on the desktop; opening a file does not.
Scope {
    id: root

    required property var settings
    required property string configHome

    readonly property var options: settings.data.cyberspace || ({})
    readonly property bool enabled: options.enabled === true
    readonly property var targetScreen: Application.screens.length > 0 ? Application.screens[0] : null
    readonly property string screenName: root.enabled && targetScreen ? targetScreen.name : ""
    property bool flying: false

    function fly() {
        if (root.enabled)
            root.flying = !root.flying;
    }
    onEnabledChanged: {
        if (!root.enabled)
            root.flying = false;
    }

    // The active theme's colours.
    Material {
        id: material
        configHome: root.configHome
    }
    GlassPalette {
        id: colors
        configHome: root.configHome
        theme: material.theme
    }

    DesktopWindow {
        id: desk

        screenName: root.targetScreen ? root.targetScreen.name : ""
        visible: root.enabled

        S.CyberScene {
            id: scene

            parent: root.flying ? flight.contentItem : desk.contentItem
            anchors.fill: parent
            // Off, it reads no folder and draws nothing.
            visible: root.enabled
            focus: true
            home: root.options.root || ""
            maxFps: root.options.fps || 30
            flying: root.flying
            mouseLook: root.options.mouseLook !== false
            playing: root.enabled && (root.flying || !(desk.paused || (S.LiveWall.onBattery && root.options.pauseOnBattery !== false)))
            accent: colors.accent
            accent2: colors.edge
            background: Qt.darker(Qt.tint("#02040a", Qt.alpha(colors.body, 0.25)), 1.6)
            onLeaveRequested: root.flying = false
            // The file's program comes to the front; the flight stays, behind it.
            onOpened: flight.keep = true
        }
    }

    Window {
        id: flight

        property bool wasActive: false
        // A file was just opened: its program taking the front does not end the flight.
        property bool keep: false

        screen: root.targetScreen
        x: root.targetScreen ? root.targetScreen.virtualX : 0
        y: root.targetScreen ? root.targetScreen.virtualY : 0
        width: root.targetScreen ? root.targetScreen.width : 0
        height: root.targetScreen ? root.targetScreen.height : 0
        flags: Qt.Tool | Qt.FramelessWindowHint
        color: "black"
        visible: root.enabled && root.flying
        onVisibleChanged: {
            flight.wasActive = false;
            flight.keep = false;
            if (flight.visible) {
                flight.raise();
                flight.requestActivate();
                // Opened from a hotkey or from nerdiumctl, Windows would leave the keyboard with
                // the window that had it.
                S.Wallpapers.focusWindow(flight);
                scene.forceActiveFocus();
            }
        }
        // Another window came to the front (Alt+Tab, a click elsewhere): back to the desktop.
        // Not when it is the program of a file opened from here: then the flight waits behind
        // it, and a click on it carries on.
        onActiveChanged: {
            if (flight.active) {
                flight.wasActive = true;
                flight.keep = false;
                scene.forceActiveFocus();
            } else if (flight.keep) {
                flight.keep = false;
            } else if (flight.wasActive) {
                root.flying = false;
            }
        }

        // Where you are.
        Column {
            z: 1
            x: 28
            y: 24
            spacing: 4

            Text {
                text: "CYBERSPACE"
                color: colors.accent
                font.family: Theme.fontFamily
                font.pixelSize: 12
                font.letterSpacing: 4
                font.bold: true
            }
            Text {
                text: scene.path.replace(/\//g, "  ›  ") + (scene.busy ? "   …" : "")
                color: "#e8f4ff"
                font.family: Theme.fontFamily
                font.pixelSize: 16
            }
        }

        // What is chosen, or pointed at.
        Rectangle {
            z: 1
            anchors.left: parent.left
            anchors.bottom: parent.bottom
            anchors.margins: 28
            visible: info.title !== ""
            width: info.implicitWidth + 32
            height: info.implicitHeight + 24
            radius: 6
            color: Qt.rgba(0, 0, 0, 0.55)
            border.width: 1
            border.color: Qt.alpha(colors.accent, 0.7)

            Column {
                id: info

                readonly property string title: scene.selectionName !== "" ? scene.selectionName : scene.hoverName

                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: info.title
                    color: "#ffffff"
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    font.bold: true
                }
                Text {
                    visible: scene.selectionName !== ""
                    text: scene.selectionDetail + (scene.selectionIsFile ? "     click again or O: open" : "     Enter: go in")
                    color: Qt.alpha(colors.accent, 0.95)
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                }
            }
        }

        // The crosshair: what it is on is what a click chooses and Enter goes into. It closes in
        // and brightens on a folder or a file.
        Item {
            id: crosshair

            readonly property bool onTarget: scene.hoverName !== ""
            readonly property color tint: onTarget ? "#ffffff" : colors.accent
            property real gap: onTarget ? 7 : 12

            z: 1
            anchors.centerIn: parent
            width: 72
            height: 72
            visible: scene.mouseLook && !scene.failed
            opacity: 0.9

            Behavior on gap {
                NumberAnimation {
                    duration: 120
                    easing.type: Easing.OutCubic
                }
            }

            Rectangle {
                anchors.centerIn: parent
                width: 3
                height: 3
                radius: 1.5
                color: crosshair.tint
            }
            // Four ticks around the middle.
            Repeater {
                model: 4

                Item {
                    id: tick

                    required property int index

                    anchors.centerIn: parent
                    width: 1
                    height: 1
                    rotation: tick.index * 90

                    Rectangle {
                        x: crosshair.gap
                        y: -1
                        width: 10
                        height: 2
                        color: crosshair.tint
                    }
                }
            }
            // Corner brackets, slowly turning.
            Item {
                anchors.fill: parent

                RotationAnimation on rotation {
                    from: 0
                    to: 360
                    duration: 14000
                    loops: Animation.Infinite
                    running: crosshair.visible && flight.visible
                }

                Repeater {
                    model: 4

                    Item {
                        id: corner

                        required property int index

                        anchors.centerIn: parent
                        width: 1
                        height: 1
                        rotation: corner.index * 90 + 45

                        Rectangle {
                            x: crosshair.onTarget ? 22 : 28
                            y: -7
                            width: 2
                            height: 14
                            color: Qt.alpha(crosshair.onTarget ? colors.edge : colors.accent, 0.85)

                            Behavior on x {
                                NumberAnimation {
                                    duration: 160
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }
            }
            // What it is on.
            Text {
                anchors.top: parent.bottom
                anchors.topMargin: 2
                anchors.horizontalCenter: parent.horizontalCenter
                visible: crosshair.onTarget
                text: scene.hoverName
                color: "#ffffff"
                style: Text.Outline
                styleColor: Qt.rgba(0, 0, 0, 0.8)
                font.family: Theme.fontFamily
                font.pixelSize: 13
            }
        }

        Text {
            z: 1
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 28
            horizontalAlignment: Text.AlignRight
            text: "W A S D  fly      " + (scene.mouseLook ? "mouse" : "drag") + "  look      Shift  faster      Space / C  up / down\nclick  choose      Enter or fly in  go into folder      click twice / O  open file      Backspace  folder above      Home  start      Esc  leave"
            color: Qt.rgba(1, 1, 1, 0.55)
            font.family: Theme.fontFamily
            font.pixelSize: 12
            lineHeight: 1.4
        }

        Text {
            z: 1
            anchors.centerIn: parent
            visible: scene.failed
            text: "Cyberspace needs Direct3D 11 and could not start."
            color: "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: 16
        }
    }
}
