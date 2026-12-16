pragma ComponentBehavior: Bound
import QtQuick

// A slab of cut glass for the bar and the dock, from the theme's Material: a tinted body, a sheen
// along the top, panes cut on a slant like the NerdiumShell mark (each one catching the light a
// little differently, some with a bright facet) and a gold rim. play() sends a band of light across
// it (the bar and the dock call it when the cursor comes onto them): it glints at each cut and
// breaks into the rim's colours where it meets the edge, as light through cut glass. Drawn once on
// a Canvas and again only while the light moves, so a still bar costs nothing.
Canvas {
    id: glass

    required property Material material
    property real radius: 12
    // With material shimmer "always", it also sweeps on its own every material.shimmerEvery seconds.
    property bool shimmerEnabled: true
    // How bright the sweep gets: a bar full of text wants it softer than the dock.
    property real shimmerStrength: 1.0

    // Where the sweep is: -1 while no light moves, 0..1 across.
    property real phase: -1

    function play() {
        if (!glass.material.shimmer || sweep.running)
            return;
        sweep.restart();
    }

    onPhaseChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onRadiusChanged: requestPaint()
    Connections {
        target: glass.material
        function onSpecChanged() {
            glass.requestPaint();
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

    onPaint: {
        const ctx = getContext("2d");
        const m = glass.material;
        const w = width, h = height;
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

        // The sweep: a slanted band of light with colour split off at its edges.
        const band = Math.max(h * 1.8, 70);
        const cx = -band - slant + Math.max(0, glass.phase) * (w + 2 * band + 2 * slant);
        const fade = Math.sin(Math.PI * Math.max(0, glass.phase)) * glass.shimmerStrength;
        if (glass.phase >= 0) {
            ctx.globalCompositeOperation = "lighter";
            ctx.beginPath();
            ctx.moveTo(cx - band / 2 + slant, 0);
            ctx.lineTo(cx + band / 2 + slant, 0);
            ctx.lineTo(cx + band / 2, h);
            ctx.lineTo(cx - band / 2, h);
            ctx.closePath();
            const light = ctx.createLinearGradient(cx - band / 2, 0, cx + band / 2 + slant, 0);
            light.addColorStop(0.0, "rgba(0,0,0,0)");
            light.addColorStop(0.22, glass.rgba("#3fe0ff", 0.16 * fade));
            light.addColorStop(0.4, glass.rgba(m.sheen[0], 0.55 * fade));
            light.addColorStop(0.5, glass.rgba("#ffffff", 0.7 * fade));
            light.addColorStop(0.62, glass.rgba(m.facets[0], 0.45 * fade));
            light.addColorStop(0.8, glass.rgba("#ff5fb4", 0.16 * fade));
            light.addColorStop(1.0, "rgba(0,0,0,0)");
            ctx.fillStyle = light;
            ctx.fill();

            // Glints where the light crosses a cut.
            for (let k = 0; k < cuts.length; ++k) {
                const gx = cuts[k] + slant * 0.85;
                const d = Math.abs(gx - (cx + slant * 0.85)) / (band * 0.6);
                if (d > 1)
                    continue;
                const s = (1 - d) * fade;
                const gy = h * 0.15;
                const size = h * 0.55 * s + 2;
                const dot = ctx.createRadialGradient(gx, gy, 0, gx, gy, size);
                dot.addColorStop(0, glass.rgba("#ffffff", 0.9 * s));
                dot.addColorStop(0.3, glass.rgba(m.sheen[0], 0.35 * s));
                dot.addColorStop(1, "rgba(0,0,0,0)");
                ctx.fillStyle = dot;
                ctx.fillRect(gx - size, gy - size, 2 * size, 2 * size);
                ctx.strokeStyle = glass.rgba("#ffffff", 0.7 * s);
                ctx.beginPath();
                ctx.moveTo(gx - size * 1.6, gy);
                ctx.lineTo(gx + size * 1.6, gy);
                ctx.moveTo(gx, gy - size * 0.9);
                ctx.lineTo(gx, gy + size * 0.9);
                ctx.stroke();
            }
            ctx.globalCompositeOperation = "source-over";
        }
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

        // Where the sweep meets the edge, the light breaks into the rim's colours.
        if (glass.phase >= 0 && fade > 0.01) {
            const reach = band * 1.4;
            const lo = cx + slant / 2 - reach, hi = cx + slant / 2 + reach;
            ctx.save();
            ctx.beginPath();
            ctx.rect(lo, -2, hi - lo, h + 4);
            ctx.clip();
            const prism = ctx.createLinearGradient(lo, 0, hi, 0);
            const n = m.edge.length;
            prism.addColorStop(0, "rgba(0,0,0,0)");
            for (let i = 0; i < n; ++i) {
                const at = 0.12 + 0.76 * (n === 1 ? 0.5 : i / (n - 1));
                prism.addColorStop(at, glass.rgba(m.edge[i], Math.min(1, 1.4 * fade) * (1 - Math.abs(at - 0.5) * 1.2)));
            }
            prism.addColorStop(1, "rgba(0,0,0,0)");
            ctx.lineWidth = 2.2;
            ctx.strokeStyle = prism;
            glass.rounded(ctx, 1.1, 1.1, w - 2.2, h - 2.2, Math.max(0, r - 1.1));
            ctx.stroke();
            ctx.restore();
        }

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
