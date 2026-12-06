import QtQuick
import waku as W

// Quickshell.Wayland's ScreencopyView over a DWM thumbnail (WindowThumbnail). A Toplevel from
// ToplevelManager (anything with an `hwnd`) as `captureSource` shows that window, always live, as
// the Windows taskbar previews do. A screen as the source shows nothing: Windows does not let a
// shell copy a screen without the capture picker. `paintCursor` has no effect, and captureFrame()
// does nothing (the thumbnail is live anyway).
//
// As with WindowThumbnail, the compositor draws the preview above the window that holds it, so QML
// cannot paint over it, and a parent's clip does not clip it.
Item {
    id: root

    // var: a Toplevel, a screen or anything with an `hwnd`.
    property var captureSource: null
    property bool live: false
    property bool paintCursor: false
    property size constraintSize: Qt.size(0, 0)

    final readonly property bool hasContent: thumb.available
    final readonly property size sourceSize: Qt.size(thumb.sourceWidth, thumb.sourceHeight)

    signal stopped

    function captureFrame() {
    }

    implicitWidth: constraintSize.width > 0 && sourceSize.width > 0 ? Math.min(constraintSize.width, constraintSize.height * sourceSize.width / Math.max(1, sourceSize.height)) : sourceSize.width
    implicitHeight: sourceSize.width > 0 ? implicitWidth * sourceSize.height / sourceSize.width : 0

    onHasContentChanged: if (!hasContent && captureSource !== null)
        root.stopped()

    W.WindowThumbnail {
        id: thumb
        anchors.fill: parent
        hwnd: root.captureSource !== null && root.captureSource.hwnd !== undefined ? Number(root.captureSource.hwnd) : 0
        active: root.visible && hwnd !== 0
    }
}
