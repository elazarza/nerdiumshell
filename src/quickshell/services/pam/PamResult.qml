pragma Singleton
import QtQuick

// Quickshell.Services.Pam's PamResult.
QtObject {
    enum Enum {
        Success = 0,
        Failed = 1,
        Error = 2,
        MaxTries = 3
    }

    function toString(value) {
        const names = ["Success", "Failed", "Error", "MaxTries"];
        return names[value] !== undefined ? names[value] : "Invalid";
    }
}
