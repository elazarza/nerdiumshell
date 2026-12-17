pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

// A slab of cut glass for the bar and the dock, from the theme's Material: a tinted body, a sheen
// along the top, panes cut on a slant like the NerdiumShell mark (each one catching the light a
// little differently, some with a bright facet) and a gold rim. play() sends a band of light across
// it (the bar and the dock call it when the cursor comes onto them): it glints at each cut and
// breaks into the rim's colours where it meets the edge, as light through cut glass.
//
// Both layers are painted once (again only when the size or the theme changes): the glass, and the
// light as it would look everywhere at once. The sweep only slides a soft mask over the light, on
// the GPU, so no JavaScript paints while it runs: a JS repaint per frame kept the shell's thread busy
// and dropped the clicks made on the bar while the light was moving.
Item {
    id: glass

    required property Material material
    property real radius: 12
    // With material shimmer "always", it also sweeps on its own every material.shimmerEvery seconds.
    property bool shimmerEnabled: true
    // How bright the sweep gets: a bar full of text wants it softer than the dock.
    property real shimmerStrength: 1.0

    // Where the sweep is: -1 while no light moves, 0..1 across.
    property real phase: -1

    // The shape shared by both layers.
    readonly property real slant: height * 0.62
    readonly property real step: Math.max(height * 2.4, 140)
    readonly property real band: Math.max(height * 1.8, 70)

    function play() {
        if (!glass.material.shimmer || sweep.running)
            return;
        sweep.restart();
    }
    function repaint() {
        base.requestPaint();
        light.requestPaint();
    }

    // The size both layers are painted at. While the item is resizing (the dock grows with its
    // magnified icons, frame by frame) the last paint is stretched to fit, and the layers are
    // painted again once the size has rested: a JavaScript repaint on every frame of that
    // animation kept the shell's thread so busy that clicks on the dock's icons were lost.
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

    NumberAnimation {
        id: sweep
        target: glass
        property: "phase"
        from: 0
        to: 1
        duration: 1700
        easing.type: Easing.InOutSine
        onStopped: glass.phase = -1
    }

    Timer {
        interval: glass.material.shimmerEvery * 1000
        repeat: true
        running: glass.visible && glass.shimmerEnabled && glass.material.active && glass.material.shimmerMode === "always"
        onTriggered: glass.play()
    }

    function rgba(c, a) {
        const q = Qt.color(c);
        return "rgba(" + Math.round(q.r * 255) + "," + Math.round(q.g * 255) + "," + Math.round(q.b * 255) + "," + Math.max(0, Math.min(1, q.a * a)).toFixed(3) + ")";
    }
    // The same faceting on every paint: a pane's look depends on its number only.
    function rnd(i, k) {
        const s = Math.sin(i * 127.1 + k * 311.7) * 43758.5453;
        return s - Math.floor(s);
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
    function stops(g, colors, alpha) {
        const n = colors.length;
        for (let i = 0; i < n; ++i)
            g.addColorStop(n === 1 ? 0 : i / (n - 1), rgba(colors[i], alpha));
    }

    // Where the panes are cut: the same on every paint, a pane's width depends on its number only.
    function cuts(w) {
        const out = [];
        const slant = glass.slant, step = glass.step;
        for (let i = 0, x = -slant - step * 0.35; x < w + slant; ++i) {
            const next = x + step * (0.7 + 0.6 * glass.rnd(i, 1));
            out.push({ i: i, x: x, next: next });
            x = next;
        }
        return out;
    }

    // The glass.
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
            const r = Math.max(0, Math.min(glass.radius, h / 2, w / 2));
            const slant = h * 0.62;
            const step = Math.max(h * 2.4, 140);

            ctx.save();
            glass.rounded(ctx, 0.5, 0.5, w - 1, h - 1, r);
            ctx.clip();

            // The body.
            const body = ctx.createLinearGradient(0, 0, 0, h);
            glass.stops(body, m.body, m.bodyAlpha);
            ctx.fillStyle = body;
            ctx.fillRect(0, 0, w, h);

            // Light caught deep in the glass, warm in the middle.
            const glow = ctx.createRadialGradient(w / 2, h * 1.4, 0, w / 2, h * 1.4, Math.max(w * 0.55, h));
            glow.addColorStop(0, glass.rgba(m.facets[m.facets.length - 1], 0.34));
            glow.addColorStop(1, glass.rgba(m.facets[m.facets.length - 1], 0));
            ctx.fillStyle = glow;
            ctx.fillRect(0, 0, w, h);

            // The panes: cut on a slant, each a shade of its own, some with a bright facet from the top.
            const cuts = [];
            for (let i = 0, x = -slant - step * 0.35; x < w + slant; ++i) {
                const next = x + step * (0.7 + 0.6 * glass.rnd(i, 1));
                const tone = glass.rnd(i, 2);
                ctx.beginPath();
                ctx.moveTo(x + slant, 0);
                ctx.lineTo(next + slant, 0);
                ctx.lineTo(next, h);
                ctx.lineTo(x, h);
                ctx.closePath();
                const pane = ctx.createLinearGradient(x, 0, next + slant, h);
                pane.addColorStop(0, glass.rgba(m.facets[1 % m.facets.length], 0.03 + 0.26 * tone));
                pane.addColorStop(1, glass.rgba(m.facets[m.facets.length - 1], 0.02 + 0.08 * tone));
                ctx.fillStyle = pane;
                ctx.fill();

                if (glass.rnd(i, 3) > 0.35) {
                    // A facet, like the light cut into each pane of the mark.
                    const a = x + slant + (next - x) * (0.05 + 0.25 * glass.rnd(i, 4));
                    const b = a + (next - x) * (0.45 + 0.4 * glass.rnd(i, 5));
                    const depth = h * (0.55 + 0.4 * glass.rnd(i, 6));
                    ctx.beginPath();
                    ctx.moveTo(a, 0);
                    ctx.lineTo(b, 0);
                    ctx.lineTo(a - slant * depth / h + (b - a) * 0.15, depth);
                    ctx.closePath();
                    const facet = ctx.createLinearGradient(a, 0, a, depth);
                    facet.addColorStop(0, glass.rgba(m.facets[0], 0.58));
                    facet.addColorStop(0.6, glass.rgba(m.facets[1 % m.facets.length], 0.16));
                    facet.addColorStop(1, glass.rgba(m.facets[1 % m.facets.length], 0.04));
                    ctx.fillStyle = facet;
                    ctx.fill();
                }
                cuts.push(x);
                x = next;
            }

            // The cut lines: light breaks at each one, a bright core with the colours of the rim split
            // off to either side, bright at the top and fading down.
            const split = [[-1.3, m.edge[2 % m.edge.length], 0.45], [1.3, m.edge[4 % m.edge.length], 0.4], [0, m.facets[0], 0.75]];
            ctx.lineWidth = 1;
            for (let j = 0; j < cuts.length; ++j) {
                const x = cuts[j];
                for (let q = 0; q < split.length; ++q) {
                    const line = ctx.createLinearGradient(0, 0, 0, h);
                    line.addColorStop(0, glass.rgba(split[q][1], split[q][2]));
                    line.addColorStop(0.7, glass.rgba(split[q][1], split[q][2] * 0.25));
                    line.addColorStop(1, glass.rgba(split[q][1], 0.03));
                    ctx.strokeStyle = line;
                    ctx.beginPath();
                    ctx.moveTo(x + slant + split[q][0], 0);
                    ctx.lineTo(x + split[q][0], h);
                    ctx.stroke();
                }
            }

            // Light gathered along the bottom edge, as in a thick slab of glass.
            const floor = ctx.createLinearGradient(0, h * 0.7, 0, h);
            floor.addColorStop(0, glass.rgba(m.facets[m.facets.length - 1], 0));
            floor.addColorStop(1, glass.rgba(m.facets[m.facets.length - 1], 0.32));
            ctx.fillStyle = floor;
            ctx.fillRect(0, h * 0.7, w, h * 0.3);

            // The sheen along the top.
            const sheen = ctx.createLinearGradient(0, 0, 0, h * 0.58);
            sheen.addColorStop(0, glass.rgba(m.sheen[0], 0.5));
            sheen.addColorStop(0.3, glass.rgba(m.sheen[m.sheen.length - 1], 0.16));
            sheen.addColorStop(1, glass.rgba(m.sheen[m.sheen.length - 1], 0));
            ctx.fillStyle = sheen;
            ctx.fillRect(0, 0, w, h * 0.58);

            ctx.restore();

            // The rim: gold, lit from above.
            const rim = ctx.createLinearGradient(0, 0, 0, h);
            rim.addColorStop(0, glass.rgba(m.sheen[0], 0.95));
            rim.addColorStop(0.45, glass.rgba(m.rim, 0.8));
            rim.addColorStop(1, glass.rgba(m.facets[m.facets.length - 1], 0.7));
            ctx.lineWidth = 1.4;
            ctx.strokeStyle = rim;
            glass.rounded(ctx, 0.6, 0.6, w - 1.2, h - 1.2, Math.max(0, r - 0.6));
            ctx.stroke();

            const top = ctx.createLinearGradient(r, 0, w - r, 0);
            top.addColorStop(0, glass.rgba(m.sheen[0], 0));
            top.addColorStop(0.3, glass.rgba(m.sheen[0], 0.85));
            top.addColorStop(0.7, glass.rgba(m.sheen[0], 0.85));
            top.addColorStop(1, glass.rgba(m.sheen[0], 0));
            ctx.strokeStyle = top;
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(r, 1.6);
            ctx.lineTo(w - r, 1.6);
            ctx.stroke();
        }
    }

    // The light, everywhere at once: a bright wash with the colours split off a white core, a glint
    // at every cut and the rim broken into the edge colours. Only the band of it under the mask shows.
    Canvas {
        id: light
        anchors.fill: parent
        canvasSize: Qt.size(Math.max(1, glass.paintWidth), Math.max(1, glass.paintHeight))
        visible: false
        layer.enabled: true

        onPaint: {
            const ctx = light.getContext("2d");
            const m = glass.material;
            const w = glass.paintWidth, h = glass.paintHeight;
            ctx.reset();
            if (w < 2 || h < 2)
                return;
            const r = Math.max(0, Math.min(glass.radius, h / 2, w / 2));
            const slant = glass.slant;

            ctx.save();
            glass.rounded(ctx, 0.5, 0.5, w - 1, h - 1, r);
            ctx.clip();
            const wash = ctx.createLinearGradient(0, 0, 0, h);
            wash.addColorStop(0, glass.rgba("#ffffff", 0.7));
            wash.addColorStop(0.45, glass.rgba(m.sheen[0], 0.5));
            wash.addColorStop(1, glass.rgba(m.facets[0], 0.32));
            ctx.fillStyle = wash;
            ctx.fillRect(0, 0, w, h);

            const cuts = glass.cuts(w);
            ctx.lineWidth = 1;
            for (let k = 0; k < cuts.length; ++k) {
                const gx = cuts[k].x + slant * 0.85;
                const gy = h * 0.15;
                const size = h * 0.55 + 2;
                const dot = ctx.createRadialGradient(gx, gy, 0, gx, gy, size);
                dot.addColorStop(0, glass.rgba("#ffffff", 0.95));
                dot.addColorStop(0.3, glass.rgba(m.sheen[0], 0.4));
                dot.addColorStop(1, "rgba(0,0,0,0)");
                ctx.fillStyle = dot;
                ctx.fillRect(gx - size, gy - size, 2 * size, 2 * size);
                ctx.strokeStyle = glass.rgba("#ffffff", 0.75);
                ctx.beginPath();
                ctx.moveTo(gx - size * 1.6, gy);
                ctx.lineTo(gx + size * 1.6, gy);
                ctx.moveTo(gx, gy - size * 0.9);
                ctx.lineTo(gx, gy + size * 0.9);
                ctx.stroke();
            }
            ctx.restore();

            // The rim in the edge colours, repeating along it, so the band shows a spectrum wherever
            // it meets the edge.
            const span = glass.band * 2.8;
            const prism = ctx.createLinearGradient(0, 0, span, 0);
            const n = m.edge.length;
            for (let i = 0; i < n; ++i)
                prism.addColorStop(n === 1 ? 0 : i / (n - 1), glass.rgba(m.edge[i], 1));
            // A canvas gradient does not repeat: draw it once per span.
            ctx.lineWidth = 2.2;
            for (let x0 = 0; x0 < w; x0 += span) {
                ctx.save();
                ctx.beginPath();
                ctx.rect(x0, -2, span, h + 4);
                ctx.clip();
                ctx.translate(x0, 0);
                ctx.strokeStyle = prism;
                glass.rounded(ctx, 1.1 - x0, 1.1, w - 2.2, h - 2.2, Math.max(0, r - 1.1));
                ctx.stroke();
                ctx.restore();
            }
        }
    }

    // The band that lets the light through: soft at both sides, cut on the panes' slant.
    Item {
        id: mask
        anchors.fill: parent
        visible: false
        layer.enabled: true

        Rectangle {
            readonly property real across: glass.width + 2 * glass.band + 2 * glass.slant
            width: glass.band * 1.4
            height: glass.height
            x: -width - glass.slant + Math.max(0, glass.phase) * across
            transform: Matrix4x4 {
                // Lean the top to the right by `slant`, like the cuts.
                matrix: Qt.matrix4x4(1, -glass.slant / Math.max(1, glass.height), 0, glass.slant, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1)
            }
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: "white" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }

    MultiEffect {
        anchors.fill: parent
        visible: glass.phase >= 0
        source: light
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
        opacity: Math.sin(Math.PI * Math.max(0, glass.phase)) * glass.shimmerStrength
    }
}
