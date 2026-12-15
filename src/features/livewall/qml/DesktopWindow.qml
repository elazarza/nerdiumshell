pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import waku.services as S

// A window in the desktop layer of one screen: above the wallpaper, below the desktop icons and
// every app, the way github.com/elazarza/wallrotate draws its animated backgrounds. Put a live
// wallpaper in it (an AnimatedImage, a VideoBackground, a dashboard) and stop it while `paused`:
//
//     DesktopWindow {
//         screenName: modelData.name
//         AnimatedImage { anchors.fill: parent; source: "file:///C:/walls/rain.gif"; paused: parent.paused }
//     }
//
// `screenName` is the screen (ShellScreen.name, as Application.screens has them). `paused` is true
// while nobody can see it (LiveWall.paused: locked, display off, fullscreen app or presentation,
// battery when chosen, or a window spanning the screen). The window takes no mouse input unless
// `interactive`; the desktop icons are above it either way, so an interactive one only gets what
// is forwarded to it. Hidden (`visible: false`), it leaves the layer.
Window {
    id: root

    property string screenName: ""
    property bool interactive: false
    readonly property bool paused: S.LiveWall.revision >= 0 && root.visible && S.LiveWall.paused(root)
    // The screen of `screenName`, or the primary one.
    readonly property var targetScreen: {
        const list = Application.screens;
        for (let i = 0; i < list.length; ++i) {
            if (list[i].name === root.screenName)
                return list[i];
        }
        return list.length > 0 ? list[0] : null;
    }

    function place() {
        if (!root.visible || !root.targetScreen)
            return;
        root.x = root.targetScreen.virtualX;
        root.y = root.targetScreen.virtualY;
        root.width = root.targetScreen.width;
        root.height = root.targetScreen.height;
        S.LiveWall.attach(root);
    }

    screen: targetScreen
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus | (interactive ? 0 : Qt.WindowTransparentForInput)
    color: "black"
    visible: true
    onVisibleChanged: {
        if (visible)
            Qt.callLater(root.place);
        else
            S.LiveWall.detach(root);
    }
    onTargetScreenChanged: Qt.callLater(root.place)
    Component.onCompleted: Qt.callLater(root.place)
}
