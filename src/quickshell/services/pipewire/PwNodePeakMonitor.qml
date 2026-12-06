import QtQuick
import waku.services as S

// Quickshell.Services.Pipewire's PwNodePeakMonitor over the Windows endpoint meter: `peaks` per
// channel (0 to 1), `peak` the largest and `channels` their PwAudioChannel positions. A "source"
// node (the default input) meters the input; any other node meters the default output, so an app
// stream shows the output it plays into. An input only meters while a program captures from it.
QtObject {
    id: root

    // var: a PwNode, or any object with a `kind`.
    property var node: null
    property bool enabled: true

    final readonly property list<real> peaks: meter.peaks
    final readonly property real peak: meter.peak
    final readonly property list<int> channels: layout(meter.peaks.length)

    // The usual speaker order for a channel count (WAVEFORMATEXTENSIBLE), as PwAudioChannel values.
    function layout(count) {
        switch (count) {
        case 0:
            return [];
        case 1:
            return [2];   // Mono
        case 2:
            return [3, 4];   // FrontLeft, FrontRight
        case 4:
            return [3, 4, 12, 13];   // + RearLeft, RearRight
        case 6:
            return [3, 4, 5, 6, 7, 8];   // FL, FR, FC, LFE, SideLeft, SideRight
        case 8:
            return [3, 4, 5, 6, 12, 13, 7, 8];   // 7.1
        default:
            {
                const out = [];
                for (let i = 0; i < count; ++i)
                    out.push(0);   // Unknown
                return out;
            }
        }
    }

    final readonly property S.AudioPeakMeter meterObject: S.AudioPeakMeter {
        id: meter
        enabled: root.enabled && root.node !== null
        input: root.node !== null && root.node.kind === "source"
    }
}
