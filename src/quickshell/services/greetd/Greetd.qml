pragma Singleton
import QtQuick

// Quickshell.Services.Greetd's Greetd singleton. greetd is a Linux login daemon; Windows signs in
// on its own secure desktop, which no shell can replace. `available` is false, the state stays
// Inactive and every request reports error(), so a greeter shell loads and shows why it cannot run.
QtObject {
    id: root

    final readonly property bool available: false
    final readonly property int state: 0
    final readonly property string user: ""

    readonly property string unavailableReason: "greetd is not available on Windows: Windows signs in on its own secure desktop"

    signal authMessage(string message, bool error, bool responseRequired, bool echoResponse)
    signal authFailure(string message)
    signal readyToLaunch
    signal launched
    signal error(string error)

    function createSession(user) {
        root.error(unavailableReason);
    }

    function cancelSession() {
    }

    function respond(response) {
        root.error(unavailableReason);
    }

    function launch(command, environment, quit) {
        root.error(unavailableReason);
    }
}
