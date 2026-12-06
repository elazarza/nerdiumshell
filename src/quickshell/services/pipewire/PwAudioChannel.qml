pragma Singleton
import QtQuick

// Quickshell.Services.Pipewire's PwAudioChannel: the speaker positions, with Pipewire's values
// (SPA_AUDIO_CHANNEL_*) for the positions Windows endpoints use.
QtObject {
    enum Enum {
        Unknown = 0,
        NA = 1,
        Mono = 2,
        FrontLeft = 3,
        FrontRight = 4,
        FrontCenter = 5,
        LowFrequencyEffects = 6,
        SideLeft = 7,
        SideRight = 8,
        FrontLeftCenter = 9,
        FrontRightCenter = 10,
        RearCenter = 11,
        RearLeft = 12,
        RearRight = 13
    }

    function toString(value) {
        const names = ["Unknown", "NA", "Mono", "FrontLeft", "FrontRight", "FrontCenter", "LowFrequencyEffects", "SideLeft", "SideRight", "FrontLeftCenter", "FrontRightCenter", "RearCenter", "RearLeft", "RearRight"];
        return names[value] !== undefined ? names[value] : "Unknown";
    }
}
