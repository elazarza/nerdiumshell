pragma Singleton
import QtQuick

// Quickshell.Services.Pipewire's PwNodeType: flags and the combinations nodes have.
QtObject {
    enum Flag {
        Untracked = 0,
        Audio = 1,
        Video = 2,
        Stream = 4,
        Source = 8,
        Sink = 16,
        AudioSink = 17,
        AudioSource = 9,
        AudioDuplex = 25,
        AudioOutStream = 21,
        AudioInStream = 13,
        VideoSource = 10,
        VideoSink = 18
    }

    function toString(value) {
        const names = {
            0: "Untracked",
            17: "AudioSink",
            9: "AudioSource",
            25: "AudioDuplex",
            21: "AudioOutStream",
            13: "AudioInStream",
            10: "VideoSource",
            18: "VideoSink"
        };
        return names[value] !== undefined ? names[value] : "Invalid";
    }
}
