pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

// The Dynamic Glass slab of the floating dock, the same one as the dock on nerdium.ipw.nz: clear
// glass tinted with the theme's background, a bright line along the top, a rim and a lower edge in
// the accent, and two sets of soft light bands (accent and second colour) that drift through it in
// opposite directions, over the rim too, so the border changes colour as they pass.
//
// Nothing is painted by JavaScript: the bands are rectangles with gradients that the GPU moves.
// They move about 10 pixels a second, so 30 steps a second look the same as every frame would and
// cost a fraction of it.
Item {
    id: glass

    required property GlassPalette glassColors
    property real radius: 17
    // A dock on the left or right edge: the light runs along it.
    property bool vertical: false
    // "always", "hover" (only while `hovered`) or "off".
    property string motion: "always"
    property bool hovered: false
    // Off while the dock is out of sight.
    property bool shown: true
    // How strong the two sets of bands are.
    property real strength: 0.62
    property real strengthFar: 0.4
    // How much of the body colour is in the glass (less: clearer).
    property real bodyOpacity: 0.62
    // Room the shadow needs around the slab.
    readonly property int shadowRoom: 44

    // A theme change fades from one set of colours to the next.
    property color body: glassColors.body
    property color accent: glassColors.accent
    property color edge: glassColors.edge
    Behavior on body {
        ColorAnimation {
            duration: 900
        }
    }
    Behavior on accent {
        ColorAnimation {
            duration: 900
        }
    }
    Behavior on edge {
        ColorAnimation {
            duration: 900
        }
    }

    readonly property real along: vertical ? height : width
    readonly property real thick: vertical ? width : height

    // Seconds of drift so far; each set goes there and back, 26 s and 17 s a way.
    property real clock: 0
    function sway(seconds: real): real {
        const t = (glass.clock / seconds) % 2;
        return -0.14 + 0.28 * (t < 1 ? t : 2 - t);
    }
    Timer {
        interval: 33
        repeat: true
        running: glass.visible && glass.shown && (glass.motion === "always" || (glass.motion === "hover" && glass.hovered))
        onTriggered: glass.clock = (glass.clock + interval / 1000) % 884
    }

    // The shadow, only outside the slab: the glass is clear, so one behind it would darken it.
    Item {
        id: shadow
        anchors.fill: parent
        anchors.margins: -2 * glass.shadowRoom
        visible: false
        layer.enabled: true

        RectangularShadow {
            x: 2 * glass.shadowRoom
            y: 2 * glass.shadowRoom + 14
            width: glass.width
            height: glass.height
            radius: glass.radius
            blur: 44
            color: "#aa000000"
        }
    }
    Item {
        id: hole
        anchors.fill: shadow
        visible: false
        layer.enabled: true

        Rectangle {
            x: 2 * glass.shadowRoom
            y: 2 * glass.shadowRoom
            width: glass.width
            height: glass.height
            radius: glass.radius
        }
    }
    MultiEffect {
        anchors.fill: shadow
        source: shadow
        maskEnabled: true
        maskInverted: true
        maskSource: hole
        // Follow the mask's soft edge (the default cuts it to whole pixels).
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1
        autoPaddingEnabled: false
        opacity: glass.shown ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: 130
            }
        }
    }

    // One soft band of light: a peak that rises over `rise` and falls over `fall` (parts of the
    // whole pattern's length), blurred by 14 pixels.
    component Band: Rectangle {
        id: band

        required property real peak
        required property real rise
        required property real fall
        required property color light
        // The pattern's length, and the same in steps, so that a dock growing under the cursor
        // does not work the profile out again on every frame.
        required property real span
        readonly property real nominal: Math.max(64, Math.round(span / 64) * 64)
        readonly property real sigma: 14 / nominal
        readonly property real from: -rise - 2.6 * sigma
        readonly property real to: fall + 2.6 * sigma
        readonly property var alphas: {
            const out = [];
            for (let i = 0; i <= 12; ++i)
                out.push(profile(from + (to - from) * i / 12));
            out[0] = 0;
            out[12] = 0;
            return out;
        }

        // The triangle convolved with a Gaussian, from the Gaussian's second integral.
        function ramp(u: real): real {
            const z = u / sigma;
            const t = 1 / (1 + 0.2316419 * Math.abs(z));
            const density = Math.exp(-z * z / 2) * 0.39894228;
            const tail = density * t * (0.31938153 + t * (-0.356563782 + t * (1.781477937 + t * (-1.821255978 + t * 1.330274429))));
            return u * (z >= 0 ? 1 - tail : tail) + sigma * density;
        }
        function profile(u: real): real {
            return Math.max(0, Math.min(1, (ramp(u + rise) - ramp(u)) / rise - (ramp(u) - ramp(u - fall)) / fall));
        }
        function at(i: int): color {
            return Qt.rgba(light.r, light.g, light.b, alphas[i]);
        }

        x: (peak - 0.5 + from) * span
        width: (to - from) * span
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: band.at(0) }
            GradientStop { position: 1 / 12; color: band.at(1) }
            GradientStop { position: 2 / 12; color: band.at(2) }
            GradientStop { position: 3 / 12; color: band.at(3) }
            GradientStop { position: 4 / 12; color: band.at(4) }
            GradientStop { position: 5 / 12; color: band.at(5) }
            GradientStop { position: 6 / 12; color: band.at(6) }
            GradientStop { position: 7 / 12; color: band.at(7) }
            GradientStop { position: 8 / 12; color: band.at(8) }
            GradientStop { position: 9 / 12; color: band.at(9) }
            GradientStop { position: 10 / 12; color: band.at(10) }
            GradientStop { position: 11 / 12; color: band.at(11) }
            GradientStop { position: 1; color: band.at(12) }
        }
    }

    // A set of bands: accent, second colour, three times over 1.6 lengths of the slab, leaning 10
    // degrees. `drift` moves it by a part of that length.
    component Lights: Item {
        id: lights

        required property real drift
        readonly property real box: glass.along * 1.6
        readonly property real span: box * 0.98481 + glass.thick * 2.2 * 0.17365

        width: glass.along
        height: glass.thick

        Item {
            x: glass.along / 2 + lights.drift * lights.box
            y: glass.thick / 2
            rotation: 10
            transformOrigin: Item.TopLeft

            Repeater {
                model: 3

                Item {
                    id: pair
                    required property int index

                    Band {
                        peak: 0.09 + 0.33 * pair.index
                        rise: 0.04
                        fall: 0.05
                        light: glass.accent
                        span: lights.span
                        height: 2 * glass.thick + 0.5 * glass.along
                        y: -height / 2
                    }
                    Band {
                        peak: 0.23 + 0.33 * pair.index
                        rise: 0.05
                        fall: 0.06
                        light: glass.edge
                        span: lights.span
                        height: 2 * glass.thick + 0.5 * glass.along
                        y: -height / 2
                    }
                }
            }
        }
    }

    // A line along the inside of the slab: the frame around a slab-shaped hole that is moved by
    // `dy` (1: a line along the top, -1.5: along the bottom); the mask below cuts the rest off.
    component InnerLine: Rectangle {
        required property real dy
        x: -border.width
        y: -border.width + dy
        width: glass.width + 2 * border.width
        height: glass.height + 2 * border.width
        radius: glass.radius + border.width
        color: "transparent"
        border.width: 6
    }

    // The slab, a plain rectangle; its layer's effect rounds it. It is a visible item on purpose:
    // Qt draws no new frame for a change inside a hidden one, so the light would stand still and
    // jump ahead when something else in the window moved.
    Item {
        id: slab
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: shape
            // Follow the mask's soft edge (the default cuts it to whole pixels).
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
            autoPaddingEnabled: false
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha(glass.body, glass.bodyOpacity)
        }
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#2effffff" }
                GradientStop { position: 0.45; color: "#0dffffff" }
                GradientStop { position: 1; color: "#38000000" }
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: glass.radius
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(glass.accent, 0.45)
        }
        InnerLine {
            dy: -1.5
            border.color: glass.accent
        }
        InnerLine {
            dy: 1
            border.color: "#a0ffffff"
        }

        Item {
            anchors.centerIn: parent
            width: glass.along
            height: glass.thick
            rotation: glass.vertical ? 90 : 0

            Lights {
                drift: glass.sway(26)
                opacity: glass.strength
            }
            Lights {
                drift: -glass.sway(17)
                opacity: glass.strengthFar
                transform: Scale {
                    origin.x: glass.along / 2
                    xScale: -1
                }
            }
        }
    }
    Rectangle {
        id: shape
        anchors.fill: parent
        radius: glass.radius
        visible: false
        layer.enabled: true
    }
}
