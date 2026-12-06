pragma Singleton
import QtQuick

// Quickshell.Services.Pam's PamError.
QtObject {
    enum Enum {
        StartFailed = 1,
        TryAuthFailed = 2,
        InternalError = 3
    }

    function toString(value) {
        const names = {
            1: "StartFailed",
            2: "TryAuthFailed",
            3: "InternalError"
        };
        return names[value] !== undefined ? names[value] : "Invalid";
    }
}
