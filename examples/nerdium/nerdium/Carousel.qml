pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import waku
import waku.services as S

// A strip of big preview cards in the middle of the screen: the installed themes (mode "themes",
// with a card that leads to the others), the themes that are not installed (mode "install":
// Nerdium's library, then all of Omarchy's catalogue, with a search and filters) or the active theme's backgrounds (mode "backgrounds", with a card to add your own). Left/Right
// or the wheel move, Enter or a click picks, Escape or a click outside closes. The card in front
// is large, the ones beside it smaller and dimmer; the current theme or background has an accent
// frame.
//
// Mode "install" has about a thousand cards. A picture from the web loads when its card comes on
// screen, small, and sharp for the card in front once it stays there; the engine keeps those it
// has shown on disk. A card that is never scrolled to downloads nothing.
Window {
    id: root

    required property var tool

    property string mode: "themes"
    property var cards: []
    property bool loading: false
    property bool wasActive: false

    // Mode "install": every card, of which `cards` are those the search and the filters let through.
    property var library: []
    property var market: []
    property bool marketLoading: false
    property bool marketMissing: false
    property string shade: ""
    property string hue: ""
    readonly property var hues: ["red", "orange", "yellow", "green", "teal", "blue", "purple", "pink", "gray"]
    readonly property var hueColors: ["#e5484d", "#f0803c", "#f0c93d", "#4cb86a", "#2fb5ac", "#4a86f0", "#9a6af0", "#ec6bb4", "#9a9da5"]

    // The theme being installed: its card's title, and why it failed.
    property string installing: ""
    property string failure: ""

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
        takeKeys();
    }

    function takeKeys() {
        if (mode === "install")
            search.forceActiveFocus();
        else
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
                out.push({
                    "key": "",
                    "title": "Get more themes",
                    "image": "",
                    "add": true,
                    "current": false
                });
                root.show(out);
            });
        } else if (mode === "install") {
            library = [];
            market = [];
            search.text = "";
            shade = "";
            hue = "";
            failure = "";
            marketLoading = true;
            marketMissing = false;
            root.tool.json(["catalog"], list => {
                root.library = list || [];
                root.loading = false;
                root.refilter();
            });
            root.tool.json(["marketplace"], answer => {
                root.marketLoading = false;
                root.marketMissing = answer === null || answer.catalogue === null;
                root.market = root.marketMissing ? [] : answer.catalogue.themes.filter(t => answer.installed.indexOf(t.slug) < 0);
                root.refilter();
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

    function hexOr(text, fallback) {
        return /^#([0-9a-f]{6}|[0-9a-f]{8})$/i.test(text || "") ? text : fallback;
    }

    // Omarchy's names for the hue of a colour, for the library themes its catalogue does not list.
    function hueOf(text) {
        const c = Qt.color(hexOr(text, "#808080"));
        if (c.hslSaturation < 0.12)
            return "gray";
        const h = c.hslHue * 360;
        return h < 15 || h >= 345 ? "red" : h < 45 ? "orange" : h < 70 ? "yellow" : h < 160 ? "green" : h < 195 ? "teal" : h < 255 ? "blue" : h < 290 ? "purple" : "pink";
    }

    // Every theme that can be installed: the library's, then Omarchy's (featured, then by stars)
    // without those the library has.
    readonly property var everything: {
        const repoOf = t => t.repo.replace("https://github.com/", "").toLowerCase();
        const byRepo = {};
        for (const t of market)
            byRepo[repoOf(t)] = t;
        const have = {};
        const out = [];
        for (const t of library) {
            const twin = byRepo[repoOf(t)];
            have[t.name] = true;
            if (repoOf(t) !== "elazarza/nerdiumshell")
                have[repoOf(t)] = true;
            if (t.installed)
                continue;
            const shipped = t.preview !== "" && !t.preview.startsWith("https:");
            out.push(entry(t.name, t.title, t.tier === "nerdium" ? "E-MaaN" : t.repo.split("/")[0], t.stars, twin ? twin.mode : t.mode, twin ? twin.hue : hueOf(t.accent), twin ? twin.tags : [], {
                "image": shipped ? t.preview : t.wallpaper,
                "mockBar": !shipped && t.wallpaper !== "",
                "web": shipped || t.wallpaper !== "" ? "" : twin ? twin.thumb : t.preview,
                "accent": hexOr(t.accent, twin ? hexOr(twin.accent, "") : ""),
                "background": hexOr(t.background, twin ? hexOr(twin.background, "") : ""),
                "foreground": hexOr(t.foreground, twin ? hexOr(twin.foreground, "") : ""),
                "note": t.tier === "nerdium" ? "made for Nerdium" : ""
            }));
        }
        const rest = market.filter(t => !have[t.slug] && !have[repoOf(t)]);
        rest.sort((a, b) => (b.featured ? 1 : 0) - (a.featured ? 1 : 0) || b.stars - a.stars);
        for (const t of rest) {
            out.push(entry("omarchy:" + t.slug, t.name, t.author, t.stars, t.mode, t.hue, t.tags, {
                "image": "",
                "mockBar": false,
                "web": t.thumb,
                "accent": hexOr(t.accent, ""),
                "background": hexOr(t.background, ""),
                "foreground": hexOr(t.foreground, ""),
                "note": t.featured ? "featured by Omarchy" : ""
            }));
        }
        return out;
    }

    function entry(key, title, author, stars, mode, hue, tags, more) {
        return Object.assign({
            "key": key,
            "title": title,
            "shade": mode,
            "hue": hue,
            "current": false,
            "words": [title, key.replace("omarchy:", ""), author, mode, hue].concat(tags || []).join(" ").toLowerCase(),
            "sub": ["by " + author, stars > 0 ? "★ " + stars : "", more.note].filter(x => x !== "").join("   ·   ")
        }, more);
    }

    // Every word typed has to be in the name, author, colour or tags; names that start with what
    // was typed come first. The card in front stays in front if it is still there.
    function refilter() {
        if (mode !== "install" || loading)
            return;
        const typed = search.text.trim().toLowerCase();
        const words = typed.split(/\s+/).filter(w => w !== "");
        const found = everything.filter(c => (shade === "" || c.shade === shade) && (hue === "" || c.hue === hue) && words.every(w => c.words.indexOf(w) >= 0));
        const named = typed === "" ? found : found.filter(c => c.title.toLowerCase().startsWith(typed));
        const front = typed === "" && cards.length > 0 && strip.currentIndex > 0 ? cards[strip.currentIndex].key : "";
        show(typed === "" ? found : named.concat(found.filter(c => named.indexOf(c) < 0)));
        const at = front === "" ? -1 : cards.findIndex(c => c.key === front);
        if (at > 0) {
            strip.currentIndex = at;
            strip.positionViewAtIndex(at, ListView.Center);
        }
    }

    // Downloads the theme while the picker shows it, then switches to it (which reloads the shell).
    // Closing the picker does not stop it.
    function install(card) {
        if (installing !== "")
            return;
        installing = card.title;
        failure = "";
        root.tool.run(["install", card.key, "-NoSet"], text => {
            const done = /Installed '([^']+)'/.exec(text);
            root.installing = "";
            if (done === null) {
                root.failure = "Could not install " + card.title + ". Check the connection and try again.";
                return;
            }
            root.tool.theme(["set", done[1]]);
            root.close();
        });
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

    // Enter right after typing: what was typed counts, not the cards from before it.
    function pickFound() {
        if (typing.running) {
            typing.stop();
            refilter();
        }
        pick(cards[strip.currentIndex]);
    }

    function pick(card) {
        if (card === undefined)
            return;
        if (card.add === true && mode === "themes") {
            mode = "install";
            cards = [];
            load();
            takeKeys();
            return;
        }
        if (card.add === true) {
            root.tool.run(["wallpaper", "add"], () => root.load());
            return;
        }
        if (mode === "install") {
            install(card);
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

    // One filter of the row under the search.
    component Chip: Rectangle {
        id: chip

        property string text: ""
        property bool on: false
        signal picked

        width: chipText.implicitWidth + 24
        height: 28
        radius: 14
        color: on ? Theme.accent : Qt.alpha("#ffffff", chipHover.hovered ? 0.22 : 0.12)

        Text {
            id: chipText
            anchors.centerIn: parent
            color: chip.on ? Theme.onAccent : "#ffffff"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize
            text: chip.text
        }

        HoverHandler {
            id: chipHover
        }

        TapHandler {
            onTapped: chip.picked()
        }
    }

    Column {
        id: finder

        visible: root.mode === "install"
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.max(16, (strip.y - height) / 2)
        spacing: 14

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(560, root.width * 0.6)
            height: 42
            radius: Math.min(Theme.popupRadius, 21)
            color: Qt.alpha(Theme.popupSurface, 1)
            border.color: Qt.alpha(Theme.text, 0.25)
            border.width: 1

            TextInput {
                id: search

                anchors.left: parent.left
                anchors.leftMargin: 16
                anchors.right: count.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                color: Theme.text
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 2
                onTextChanged: typing.restart()

                Keys.onEscapePressed: {
                    if (text !== "")
                        text = "";
                    else
                        root.close();
                }
                Keys.onLeftPressed: strip.decrementCurrentIndex()
                Keys.onRightPressed: strip.incrementCurrentIndex()
                Keys.onReturnPressed: root.pickFound()
                Keys.onEnterPressed: root.pickFound()
                Keys.onTabPressed: {
                    root.shade = root.shade === "" ? "dark" : root.shade === "dark" ? "light" : "";
                    root.refilter();
                }

                Text {
                    visible: search.text === ""
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.alpha(Theme.text, 0.5)
                    font: search.font
                    text: "Search by name, author, colour or tag"
                }
            }

            Text {
                id: count
                anchors.right: parent.right
                anchors.rightMargin: 16
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.alpha(Theme.text, 0.6)
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize
                text: root.marketLoading ? "Loading Omarchy's themes…" : root.marketMissing ? root.cards.length + " · Omarchy's list could not be loaded" : root.cards.length === 1 ? "1 theme" : root.cards.length + " themes"
            }
        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8

            Repeater {
                model: [["", "All"], ["dark", "Dark"], ["light", "Light"]]

                Chip {
                    required property var modelData
                    text: modelData[1]
                    on: root.shade === modelData[0]
                    onPicked: {
                        root.shade = modelData[0];
                        root.refilter();
                    }
                }
            }

            Item {
                width: 8
                height: 28
            }

            Repeater {
                model: root.hues

                // A colour; clicked again it lets go.
                Rectangle {
                    id: dot

                    required property string modelData
                    required property int index

                    objectName: "hue-" + modelData
                    width: 28
                    height: 28
                    radius: 14
                    color: "transparent"
                    border.width: root.hue === modelData ? 2 : 0
                    border.color: "#ffffff"

                    Rectangle {
                        anchors.centerIn: parent
                        width: dotHover.hovered ? 22 : 18
                        height: width
                        radius: width / 2
                        color: root.hueColors[dot.index]
                    }

                    HoverHandler {
                        id: dotHover
                    }

                    TapHandler {
                        onTapped: {
                            root.hue = root.hue === dot.modelData ? "" : dot.modelData;
                            root.refilter();
                        }
                    }
                }
            }
        }
    }

    Timer {
        id: typing
        interval: 120
        onTriggered: root.refilter()
    }

    ListView {
        id: strip

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: root.cardH + 110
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
            readonly property string picture: modelData.image
            // A preview from the web, and Omarchy's larger copy of it.
            readonly property string web: modelData.web || ""
            readonly property string webLarge: web.startsWith("https://cdn.themes.omarchy.org/") && web.endsWith("/480.webp") ? web.replace(/480\.webp$/, "1200.webp") : ""
            property bool settled: false

            onFrontChanged: {
                settled = false;
                if (front)
                    settle.restart();
                else
                    settle.stop();
            }
            Component.onCompleted: if (front)
                settle.restart()

            Timer {
                id: settle
                interval: 250
                onTriggered: card.settled = true
            }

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
                        visible: card.picture !== ""
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(root.cardW * 1.5, root.cardH * 1.5)
                        source: card.picture !== "" ? Thumbnails.url(card.picture, Math.round(root.cardW * 1.5)) : ""
                    }

                    Image {
                        id: small
                        objectName: "webPreview"
                        visible: status === Image.Ready
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        // Omarchy's are small already; an author's own can be a full screenshot.
                        sourceSize: card.webLarge !== "" ? undefined : Qt.size(root.cardW, root.cardH)
                        source: card.web
                    }

                    Image {
                        visible: status === Image.Ready
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectCrop
                        source: card.settled ? card.webLarge : ""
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
                                    width: height
                                    height: parent ? parent.height : 0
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
                        text: "+  " + card.modelData.title
                    }

                    // Until the preview is there, the theme's own colours.
                    Column {
                        visible: card.web !== "" && small.status !== Image.Ready
                        anchors.centerIn: parent
                        spacing: 16

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            color: card.modelData.foreground || Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(root.cardH * 0.08)
                            textFormat: Text.PlainText
                            text: card.modelData.title
                        }

                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: root.cardW * 0.18
                            height: 6
                            radius: 3
                            color: card.modelData.accent || Theme.accent
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: small.status === Image.Error
                            color: card.modelData.foreground || Theme.text
                            opacity: 0.6
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize
                            text: "The preview could not be loaded"
                        }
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
                textFormat: Text.PlainText
                text: root.installing !== "" ? "Installing " + root.installing + "…" : card.modelData.title
            }

            Text {
                visible: card.front && text !== ""
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.cardH + 66
                color: root.failure !== "" ? Theme.warn : "#ffffff"
                opacity: root.failure !== "" ? 1 : 0.75
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize + 1
                textFormat: Text.PlainText
                text: root.failure !== "" ? root.failure : card.modelData.sub || ""
            }
        }
    }

    Text {
        visible: root.loading || root.cards.length === 0
        anchors.centerIn: parent
        color: "#ffffff"
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize + 4
        text: root.loading ? "Loading…" : root.mode === "install" ? "No theme matches" : "Nothing to show"
    }
}
