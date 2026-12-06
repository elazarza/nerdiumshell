pragma Singleton
import QtQuick

// Quickshell.Services.Pipewire's PwLinkState, with Pipewire's values. waku's links (an app stream
// into the default output) are always Active.
QtObject {
    enum Enum {
        Error = -2,
        Unlinked = -1,
        Init = 0,
        Negotiating = 1,
        Allocating = 2,
        Paused = 3,
        Active = 4
    }

    function toString(value) {
        const names = {
            "-2": "Error",
            "-1": "Unlinked",
            0: "Init",
            1: "Negotiating",
            2: "Allocating",
            3: "Paused",
            4: "Active"
        };
        return names[value] !== undefined ? names[value] : "Invalid";
    }
}
