import QtQuick

// A filled line graph of `values` (newest last), scaled to `maximum` (0: the largest value).
Canvas {
    id: graph

    property var values: []
    property real maximum: 100
    property color lineColor: "#ffffff"
    property color fillColor: Qt.alpha(lineColor, 0.18)

    onValuesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const n = graph.values.length;
        if (n < 2)
            return;
        let top = graph.maximum;
        if (top <= 0) {
            top = 1;
            for (let i = 0; i < n; ++i)
                top = Math.max(top, graph.values[i]);
        }
        const step = graph.width / (n - 1);
        ctx.beginPath();
        ctx.moveTo(0, graph.height);
        for (let i = 0; i < n; ++i)
            ctx.lineTo(i * step, graph.height - Math.min(1, graph.values[i] / top) * (graph.height - 2));
        ctx.lineTo(graph.width, graph.height);
        ctx.closePath();
        ctx.fillStyle = graph.fillColor;
        ctx.fill();
        ctx.beginPath();
        for (let i = 0; i < n; ++i) {
            const y = graph.height - Math.min(1, graph.values[i] / top) * (graph.height - 2);
            if (i === 0)
                ctx.moveTo(0, y);
            else
                ctx.lineTo(i * step, y);
        }
        ctx.strokeStyle = graph.lineColor;
        ctx.lineWidth = 1.5;
        ctx.stroke();
    }
}
