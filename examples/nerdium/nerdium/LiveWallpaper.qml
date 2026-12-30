pragma ComponentBehavior: Bound
import QtQuick
import QtQml
import Quickshell.Io
import waku
import waku.widgets
import waku.services as S

// Animated backgrounds (from github.com/elazarza/wallrotate): a GIF or a video on a screen, drawn
// in the desktop layer (above the still wallpaper, below the desktop icons). The rotation decides
// which screens animate (settings.rotation.animated) and writes each screen's file to
// themes\.rotate.json ("live": one entry per screen, left to right, with `animated` set or empty);
// this draws them. Each one stops while nobody can see it (LiveWall: covered, locked, display off,
// fullscreen app or presentation, battery when chosen), so it costs nothing then.
Scope {
    id: root

    required property var settings
    required property string configHome
    // A screen something else draws on (the cyberspace background): nothing plays there.
    property string skipScreen: ""

    readonly property var rotation: settings.data.rotation
    // The screens, left to right then top to bottom, as the rotation numbers them.
    readonly property var orderedScreens: {
        const list = Application.screens.slice();
        list.sort((a, b) => a.virtualX !== b.virtualX ? a.virtualX - b.virtualX : a.virtualY - b.virtualY);
        return list;
    }
    property var live: []

    FileView {
        id: state
        path: root.configHome + "/themes/.rotate.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const parsed = JSON.parse(text());
                root.live = parsed && parsed.live ? parsed.live : [];
            } catch (e) {
                root.live = [];
            }
        }
        onLoadFailed: root.live = []
    }

    Binding {
        target: S.LiveWall
        property: "pauseWhenCovered"
        value: root.rotation.pauseWhenCovered !== false
    }
    Binding {
        target: S.LiveWall
        property: "pauseOnBattery"
        value: root.rotation.pauseOnBattery === true
    }

    // One desktop-layer window per screen (Instantiator: this is no visual item, so a Repeater
    // would make nothing), shown while that screen has a GIF or video.
    Instantiator {
        model: root.orderedScreens.length

        delegate: DesktopWindow {
            id: win

            required property int index
            readonly property var entry: win.index < root.live.length ? root.live[win.index] : null
            // An animated background picked by hand (`pinned`) plays even while the rotation's
            // animated mode is off.
            readonly property string file: entry && entry.animated && ((root.rotation.animated || {}).mode !== "off" || entry.pinned === true) ? entry.animated : ""
            readonly property string kind: file !== "" ? S.LiveWall.mediaKind(file) : ""

            screenName: root.orderedScreens[win.index].name
            visible: (win.kind === "gif" || win.kind === "video") && (root.skipScreen === "" || win.screenName !== root.skipScreen)

            // Under the GIF or video: its poster (a picture of the same name beside it), else the
            // screen's still wallpaper. A video paused before its first frame (a window covered
            // the screen when it started) or one that cannot be played then shows a picture, not
            // the window's black.
            readonly property var stills: {
                if (win.file === "")
                    return [];
                const base = win.file.replace(/\.[^.\\/]+$/, "");
                const list = [base + ".jpg", base + ".png", base + ".webp"];
                if (win.entry && win.entry.still)
                    list.push(win.entry.still);
                return list;
            }
            property int stillIndex: 0
            onStillsChanged: win.stillIndex = 0

            Image {
                anchors.fill: parent
                source: win.stillIndex < win.stills.length ? "file:///" + win.stills[win.stillIndex].replace(/\\/g, "/") : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                onStatusChanged: {
                    if (status === Image.Error && win.stillIndex < win.stills.length)
                        win.stillIndex = win.stillIndex + 1;
                }
            }

            AnimatedImage {
                anchors.fill: parent
                visible: win.kind === "gif"
                source: win.kind === "gif" ? "file:///" + win.file.replace(/\\/g, "/") : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                playing: visible && !win.paused
            }

            S.VideoBackground {
                anchors.fill: parent
                visible: win.kind === "video"
                source: win.kind === "video" ? win.file : ""
                playing: visible && !win.paused
                maxFps: root.rotation.videoFps || 60
            }
        }
    }
}
