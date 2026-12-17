pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import waku
import waku.services as S

// A strip of big preview cards in the middle of the screen: the installed themes (mode "themes")
// or the active theme's backgrounds (mode "backgrounds", with a card to add your own). Left/Right
// or the wheel move, Enter or a click picks, Escape or a click outside closes. The card in front
// is large, the ones beside it smaller and dimmer; the current theme or background has an accent
// frame.
Window {
    id: root

    required property var tool

    property string mode: "themes"
    property var cards: []
    property bool loading: false
    property bool wasActive: false

    readonly property real cardW: Math.round(Math.min(width * 0.42, 880))
    readonly property real cardH: Math.round(cardW * 9 / 16)

    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    color: "transparent"
    visible: false

    function open(m) {
        mode = m;
        const s = Qt.application.screens.length > 0 ? Qt.application.screens[0] : null;
        if (s) {
            x = s.virtualX;
            y = s.virtualY;
            width = s.width;
            height = s.height;
        }
        cards = [];
        load();
        wasActive = false;
        visible = true;
        requestActivate();
        S.Wallpapers.focusWindow(root);
        keys.forceActiveFocus();
    }

    function close() {
        visible = false;
    }

    function load() {
        loading = true;
        if (mode === "themes") {
            root.tool.json(["list"], list => {
                const out = (list || []).map(t => ({
                    "key": t.name,
                    "title": t.title,
                    "image": t.preview !== "" ? t.preview : t.wallpaper,
                    "mockBar": t.preview === "",
                    "current": t.current,
                    "accent": t.accent,
                    "background": t.background,
                    "foreground": t.foreground
                }));
                root.show(out);
            });
        } else {
            root.tool.json(["wallpaper", "list"], w => {
                const files = w ? w.files : [];
                const out = files.map(f => ({
                    "key": f.path,
                    "title": (f.extra ? f.name + "  · yours" : f.name) + (f.animated === true ? "  · animated" : ""),
                    // An animated background shows its poster (a still beside it), if it has one.
                    "image": f.animated === true ? (f.poster || "") : f.path,
                    "mockBar": false,
                    "current": w !== null && f.path === w.current
                }));
                out.push({
                    "key": "",
                    "title": "Add backgrounds",
                    "image": "",
                    "add": true,
                    "current": false
                });
                root.show(out);
            });
        }
    }

    function show(list) {
        loading = false;
        cards = list;
        let i = 0;
        for (let k = 0; k < list.length; ++k)
            if (list[k].current)
                i = k;
        strip.currentIndex = i;
        strip.positionViewAtIndex(i, ListView.Center);
    }

    function pick(card) {
        if (card === undefined)
            return;
        if (card.add === true) {
            root.tool.run(["wallpaper", "add"], () => root.load());
            return;
        }
        if (mode === "themes")
            root.tool.theme(["set", card.key]);
        else
            root.tool.theme(["wallpaper", "set", card.key]);
        close();
    }

    onActiveChanged: {
        if (active)
            wasActive = true;
        else if (visible && wasActive)
            close();
    }

    Rectangle {
        anchors.fill: parent
        color: "#000000"
        opacity: 0.6

        TapHandler {
            onTapped: root.close()
        }
    }

    Item {
        id: keys

        focus: true
        Keys.onEscapePressed: root.close()
        Keys.onLeftPressed: strip.decrementCurrentIndex()
        Keys.onRightPressed: strip.incrementCurrentIndex()
        Keys.onReturnPressed: root.pick(root.cards[strip.currentIndex])
        Keys.onEnterPressed: root.pick(root.cards[strip.currentIndex])
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Home)
                strip.currentIndex = 0;
            else if (event.key === Qt.Key_End)
                strip.currentIndex = Math.max(0, strip.count - 1);
            else
                return;
            event.accepted = true;
        }
    }

    ListView {
        id: strip

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: root.cardH + 90
        orientation: ListView.Horizontal
        spacing: -root.cardW * 0.12
        model: root.cards
        clip: false
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: width / 2 - root.cardW / 2
        preferredHighlightEnd: width / 2 + root.cardW / 2
        highlightMoveDuration: 220
        boundsBehavior: Flickable.StopAtBounds

        WheelHandler {
            onWheel: event => {
                if (event.angleDelta.y < 0 || event.angleDelta.x < 0)
                    strip.incrementCurrentIndex();
                else
                    strip.decrementCurrentIndex();
            }
        }

        delegate: Item {
            id: card

            required property var modelData
            required property int index
            readonly property bool front: ListView.isCurrentItem
            readonly property int distance: Math.abs(index - strip.currentIndex)

            width: root.cardW
            height: strip.height
            z: 100 - distance

            Item {
                id: face

                anchors.horizontalCenter: parent.horizontalCenter
                y: 0
                width: root.cardW
                height: root.cardH
                scale: card.front ? 1 : Math.max(0.62, 0.82 - 0.08 * (card.distance - 1))
                // Cards further back are darker, not see-through.
                readonly property real shade: card.front ? 0 : Math.min(0.75, 0.4 + 0.15 * (card.distance - 1))

                Behavior on scale {
                    NumberAnimation {
                        duration: 200
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -3
                    radius: Theme.popupRadius + 3
                    color: card.modelData.current ? Theme.accent : Qt.alpha(Theme.text, card.front ? 0.5 : 0.15)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.popupRadius
                    clip: true
                    color: card.modelData.background !== undefined && card.modelData.background !== "" ? card.modelData.background : Theme.popupSurface

                    Image {
                        visible: card.modelData.image !== ""
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(root.cardW * 1.5, root.cardH * 1.5)
                        source: card.modelData.image !== "" ? Thumbnails.url(card.modelData.image, Math.round(root.cardW * 1.5)) : ""
                    }

                    // A theme without a preview: its wallpaper with a strip of its bar colours.
                    Rectangle {
                        visible: card.modelData.mockBar === true
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: Math.round(root.cardH * 0.075)
                        color: Qt.alpha(card.modelData.background !== undefined && card.modelData.background !== "" ? card.modelData.background : "#000000", 0.85)

                        Row {
                            anchors.left: parent.left
                            anchors.leftMargin: height
                            anchors.verticalCenter: parent.verticalCenter
                            height: parent.height * 0.42
                            spacing: height * 0.8

                            Repeater {
                                model: 5
                                Rectangle {
                                    required property int index
                                    width: parent.height
                                    height: parent.height
                                    radius: 2
                                    color: index === 0 ? card.modelData.accent : Qt.alpha(card.modelData.foreground !== undefined ? card.modelData.foreground : "#ffffff", 0.55)
                                }
                            }
                        }

                        Text {
                            anchors.centerIn: parent
                            color: card.modelData.foreground !== undefined ? card.modelData.foreground : "#ffffff"
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(9, parent.height * 0.42)
                            text: Qt.formatDateTime(new Date(), "ddd d MMM  HH:mm")
                        }
                    }

                    Text {
                        visible: card.modelData.add === true
                        anchors.centerIn: parent
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(root.cardH * 0.09)
                        text: "+  Add backgrounds"
                    }

                    Rectangle {
                        anchors.fill: parent
                        color: "#000000"
                        opacity: face.shade

                        Behavior on opacity {
                            NumberAnimation {
                                duration: 200
                            }
                        }
                    }
                }

                TapHandler {
                    onTapped: {
                        if (card.front)
                            root.pick(card.modelData);
                        else
                            strip.currentIndex = card.index;
                    }
                }
            }

            Text {
                visible: card.front
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.cardH + 28
                color: "#ffffff"
                style: Text.Outline
                styleColor: Qt.alpha("#000000", 0.4)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 10
                font.bold: true
                text: card.modelData.title
            }
        }
    }

    Text {
        visible: root.loading || root.cards.length === 0
        anchors.centerIn: parent
        color: "#ffffff"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize + 4
        text: root.loading ? "Loading…" : "Nothing to show"
    }
}
