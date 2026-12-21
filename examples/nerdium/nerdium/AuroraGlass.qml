pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

// A slab of frosted polar ice with the northern lights living inside it, for the bar and the dock,
// from the theme's Material ("style": "aurora"): a night-blue body sprinkled with stars, two veils
// of aurora drifting through it in opposite directions (a near one of bright rays, a far, softer
// one), and a frost rim in front. play() makes the aurora flare up (the bar and the dock call it
// when the cursor comes onto them).
//
// Every layer is painted once (again only when the size or the theme changes). The veils are
// painted twice as wide as the slab with a pattern that repeats after one width, and the drift only
// slides them along on the GPU, so no JavaScript paints while they move: a JS repaint per frame
// keeps the shell's thread busy and loses the clicks made on the bar.
Item {
    id: glass

    required property Material material
    property real radius: 12
    property bool shimmerEnabled: true
    // How strongly the aurora shows: a bar full of text wants it softer than the dock.
    property real shimmerStrength: 1.0
    // false stops the drift (a preview sets `drift` itself).
    property bool flowing: true
    // The cursor is on the bar or the dock: with the material's flow "hover", the veils drift only
    // then (and while the flare fades after), and stand still, costing nothing, the rest of the time.
    property bool hovered: false
    readonly property bool drifting: glass.visible && glass.flowing && glass.material.flow
    readonly property bool driftPaused: glass.material.flowMode === "hover" && !glass.hovered && glass.flare <= 0

    // 0..1: how far each veil has drifted (one full width per loop).
    property real drift: 0
    property real driftFar: 0
    // 0..1: the flare after play().
    property real flare: 0

    function play() {
        if (!glass.material.shimmer || !glass.visible)
            return;
        flareAnim.restart();
    }
    function repaint() {
        base.requestPaint();
        near.requestPaint();
        far.requestPaint();
        front.requestPaint();
    }

    // Painted at a rested size; while the item resizes (the dock grows with its magnified icons)
    // the last paint is stretched and painted again 160 ms after the size settles.
    property real paintWidth: 0
    property real paintHeight: 0
    function resized() {
        if (paintWidth <= 0 || paintHeight <= 0) {
            paintWidth = width;
            paintHeight = height;
            repaint();
        } else {
            settle.restart();
        }
    }
    Timer {
        id: settle
        interval: 160
        onTriggered: {
            glass.paintWidth = glass.width;
            glass.paintHeight = glass.height;
            glass.repaint();
        }
    }
    onWidthChanged: resized()
    onHeightChanged: resized()
    onRadiusChanged: repaint()
    Connections {
        target: glass.material
        function onSpecChanged() {
            glass.repaint();
        }
    }

    NumberAnimation on drift {
        from: 0
        to: 1
        duration: glass.material.flowSeconds * 1000
        loops: Animation.Infinite
        running: glass.drifting
        paused: glass.drifting && glass.driftPaused
    }
    NumberAnimation on driftFar {
        from: 0
        to: 1
        duration: glass.material.flowSeconds * 1700
        loops: Animation.Infinite
        running: glass.drifting
        paused: glass.drifting && glass.driftPaused
    }

    SequentialAnimation {
        id: flareAnim
        NumberAnimation {
            target: glass
            property: "flare"
            to: 1
            duration: 260
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: glass
            property: "flare"
            to: 0
            duration: 2200
            easing.type: Easing.InOutSine
        }
    }

    function rgba(c, a) {
        const q = Qt.color(c);
        return "rgba(" + Math.round(q.r * 255) + "," + Math.round(q.g * 255) + "," + Math.round(q.b * 255) + "," + Math.max(0, Math.min(1, q.a * a)).toFixed(3) + ")";
    }
    function rnd(i, k) {
        const s = Math.sin(i * 127.1 + k * 311.7) * 43758.5453;
        return s - Math.floor(s);
    }
    function mix(a, b, t) {
        const p = Qt.color(a), q = Qt.color(b);
        return Qt.rgba(p.r + (q.r - p.r) * t, p.g + (q.g - p.g) * t, p.b + (q.b - p.b) * t, 1);
    }
    function rounded(ctx, x, y, w, h, r) {
        ctx.beginPath();
        ctx.moveTo(x + r, y);
        ctx.lineTo(x + w - r, y);
        ctx.arcTo(x + w, y, x + w, y + r, r);
        ctx.lineTo(x + w, y + h - r);
        ctx.arcTo(x + w, y + h, x + w - r, y + h, r);
        ctx.lineTo(x + r, y + h);
        ctx.arcTo(x, y + h, x, y + h - r, r);
        ctx.lineTo(x, y + r);
        ctx.arcTo(x, y, x + r, y, r);
        ctx.closePath();
    }
    readonly property real cornerRadius: Math.max(0, Math.min(radius, paintHeight / 2, paintWidth / 2))

    // A veil of aurora, painted over two widths with a pattern that repeats after one (every wave
    // has a whole number of periods per width), so sliding it by a width loops without a seam.
    // `rays`: the near veil's fine vertical rays and bright lower hem; the far one is a soft glow.
    function paintVeil(ctx, w, h, colors, seed, rays) {
        ctx.reset();
        if (w < 2 || h < 2)
            return;
        const TAU = Math.PI * 2;
        const ph = k => glass.rnd(seed, k) * TAU;
        const step = 2;
        for (let x = 0; x < 2 * w; x += step) {
            const u = x / w;
            // Where the hem of the curtain is, and how bright this part of it burns.
            const hem = h * (rays ? 0.62 : 0.5) + h * 0.16 * Math.sin(TAU * u + ph(1)) + h * 0.07 * Math.sin(TAU * 3 * u + ph(2));
            let burn = 0.56 + 0.34 * Math.sin(TAU * 2 * u + ph(3)) + 0.22 * Math.sin(TAU * 5 * u + ph(4));
            burn = Math.max(0, Math.min(1, burn));
            burn = burn * burn * (3 - 2 * burn);
            if (rays)
                burn *= 0.45 + 0.55 * Math.abs(Math.sin(TAU * 41 * u + ph(5)) * Math.sin(TAU * 17 * u + ph(6)));
            if (burn < 0.02)
                continue;
            const hue = 0.5 + 0.5 * Math.sin(TAU * u + ph(7));
            const low = glass.mix(colors[0], colors[1 % colors.length], hue);
            const high = colors[2 % colors.length];
            const g = ctx.createLinearGradient(0, 0, 0, h);
            const at = Math.max(0.05, Math.min(0.95, hem / h));
            g.addColorStop(0, glass.rgba(high, (rays ? 0.2 : 0.3) * burn));
            g.addColorStop(Math.max(0, at - 0.42), glass.rgba(glass.mix(high, low, 0.5), (rays ? 0.5 : 0.42) * burn));
            g.addColorStop(at, glass.rgba(low, (rays ? 1.0 : 0.55) * burn));
            g.addColorStop(Math.min(1, at + (rays ? 0.07 : 0.2)), glass.rgba(low, 0));
            g.addColorStop(1, glass.rgba(low, 0));
            ctx.fillStyle = g;
            ctx.fillRect(x, 0, step + 0.5, h);
        }
    }

    // The ice: the night-blue body, a faint glow low down where the aurora light pools, and stars.
    Canvas {
        id: base
        anchors.fill: parent
        canvasSize: Qt.size(Math.max(1, glass.paintWidth), Math.max(1, glass.paintHeight))

        onPaint: {
            const ctx = base.getContext("2d");
            const m = glass.material;
            const w = glass.paintWidth, h = glass.paintHeight;
            ctx.reset();
            if (w < 2 || h < 2)
                return;
            ctx.save();
            glass.rounded(ctx, 0.5, 0.5, w - 1, h - 1, glass.cornerRadius);
            ctx.clip();
            const body = ctx.createLinearGradient(0, 0, 0, h);
            const n = m.body.length;
            for (let i = 0; i < n; ++i)
                body.addColorStop(n === 1 ? 0 : i / (n - 1), glass.rgba(m.body[i], m.bodyAlpha));
            ctx.fillStyle = body;
            ctx.fillRect(0, 0, w, h);

            const pool = ctx.createLinearGradient(0, h * 0.55, 0, h);
            pool.addColorStop(0, glass.rgba(m.aurora[0], 0));
            pool.addColorStop(1, glass.rgba(m.aurora[0], 0.16));
            ctx.fillStyle = pool;
            ctx.fillRect(0, h * 0.55, w, h * 0.45);

            // Stars: a few per hundred pixels, some brighter with a soft halo.
            const count = Math.round(w / 14);
            for (let i = 0; i < count; ++i) {
                const sx = glass.rnd(i, 11) * w, sy = glass.rnd(i, 12) * h * 0.8;
                const b = glass.rnd(i, 13);
                if (b > 0.97) {
                    const halo = ctx.createRadialGradient(sx, sy, 0, sx, sy, 2.2);
                    halo.addColorStop(0, glass.rgba(m.frost, 0.85));
                    halo.addColorStop(1, glass.rgba(m.frost, 0));
                    ctx.fillStyle = halo;
                    ctx.fillRect(sx - 2.5, sy - 2.5, 5, 5);
                } else {
                    ctx.fillStyle = glass.rgba(m.frost, 0.12 + 0.35 * b);
                    ctx.fillRect(sx, sy, 0.8, 0.8);
                }
            }
            ctx.restore();
        }
    }

    // The two veils, side by side in one layer, clipped to the slab's shape below.
    Item {
        id: veils
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Canvas {
            id: far
            width: glass.width * 2
            height: glass.height
            // Drifts right, slower.
            x: -glass.width + glass.driftFar * glass.width
            canvasSize: Qt.size(Math.max(1, glass.paintWidth * 2), Math.max(1, glass.paintHeight))
            onPaint: glass.paintVeil(far.getContext("2d"), glass.paintWidth, glass.paintHeight, [glass.material.aurora[2 % glass.material.aurora.length], glass.material.aurora[3 % glass.material.aurora.length], glass.material.aurora[2 % glass.material.aurora.length]], 7, false)
        }
        Canvas {
            id: near
            width: glass.width * 2
            height: glass.height
            // Drifts left.
            x: -glass.drift * glass.width
            canvasSize: Qt.size(Math.max(1, glass.paintWidth * 2), Math.max(1, glass.paintHeight))
            onPaint: glass.paintVeil(near.getContext("2d"), glass.paintWidth, glass.paintHeight, glass.material.aurora, 3, true)
        }
    }

    Rectangle {
        id: shape
        anchors.fill: parent
        radius: glass.cornerRadius
        visible: false
        layer.enabled: true
        color: "white"
    }

    MultiEffect {
        anchors.fill: parent
        source: veils
        maskEnabled: true
        maskSource: shape
        // No room around the slab for the blur: with it, the mask is laid over the padded area
        // and the aurora shows past the rim by up to blurMax.
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 0.08
        blurMax: 6
        brightness: 0.12 + 0.3 * glass.flare
        saturation: 0.3 + 0.3 * glass.flare
        opacity: Math.min(1, glass.shimmerStrength * (1.0 + 0.5 * glass.flare))
    }

    // In front: frost along the top, the rim, and a hem of aurora light on the lower edge.
    Canvas {
        id: front
        anchors.fill: parent
        canvasSize: Qt.size(Math.max(1, glass.paintWidth), Math.max(1, glass.paintHeight))

        onPaint: {
            const ctx = front.getContext("2d");
            const m = glass.material;
            const w = glass.paintWidth, h = glass.paintHeight;
            const r = glass.cornerRadius;
            ctx.reset();
            if (w < 2 || h < 2)
                return;
            ctx.save();
            glass.rounded(ctx, 0.5, 0.5, w - 1, h - 1, r);
            ctx.clip();
            const sheen = ctx.createLinearGradient(0, 0, 0, h * 0.5);
            sheen.addColorStop(0, glass.rgba(m.frost, 0.30));
            sheen.addColorStop(0.35, glass.rgba(m.frost, 0.07));
            sheen.addColorStop(1, glass.rgba(m.frost, 0));
            ctx.fillStyle = sheen;
            ctx.fillRect(0, 0, w, h * 0.5);
            ctx.restore();

            const rim = ctx.createLinearGradient(0, 0, 0, h);
            rim.addColorStop(0, glass.rgba(m.frost, 0.85));
            rim.addColorStop(0.5, glass.rgba(m.rim, 0.45));
            rim.addColorStop(1, glass.rgba(m.aurora[0], 0.65));
            ctx.lineWidth = 1.2;
            ctx.strokeStyle = rim;
            glass.rounded(ctx, 0.6, 0.6, w - 1.2, h - 1.2, Math.max(0, r - 0.6));
            ctx.stroke();

            const top = ctx.createLinearGradient(r, 0, w - r, 0);
            top.addColorStop(0, glass.rgba(m.frost, 0));
            top.addColorStop(0.25, glass.rgba(m.frost, 0.9));
            top.addColorStop(0.75, glass.rgba(m.frost, 0.9));
            top.addColorStop(1, glass.rgba(m.frost, 0));
            ctx.strokeStyle = top;
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(r, 1.5);
            ctx.lineTo(w - r, 1.5);
            ctx.stroke();

            const hem = ctx.createLinearGradient(r, 0, w - r, 0);
            const n = m.aurora.length;
            hem.addColorStop(0, glass.rgba(m.aurora[0], 0));
            for (let i = 0; i < n; ++i)
                hem.addColorStop(0.15 + 0.7 * (n === 1 ? 0.5 : i / (n - 1)), glass.rgba(m.aurora[i], 0.75));
            hem.addColorStop(1, glass.rgba(m.aurora[n - 1], 0));
            ctx.strokeStyle = hem;
            ctx.beginPath();
            ctx.moveTo(r, h - 1.4);
            ctx.lineTo(w - r, h - 1.4);
            ctx.stroke();
        }
    }
}
