pragma Singleton
import QtQuick

// Quickshell.Services.Greetd's GreetdState.
QtObject {
    enum Enum {
        Inactive = 0,
        Authenticating = 1,
        ReadyToLaunch = 2,
        Launching = 3,
        Launched = 4
    }

    function toString(value) {
        const names = ["Inactive", "Authenticating", "ReadyToLaunch", "Launching", "Launched"];
        return names[value] !== undefined ? names[value] : "Invalid";
    }
}
