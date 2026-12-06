import QtQuick

// Quickshell.Services.Pam's PamContext. PAM is Linux's authentication stack; Windows has none, and
// a waku lock screen does not need it: WlSessionLock hands locking to the Windows lock screen, which
// checks the password itself. start() fails with PamError.StartFailed, so a lock screen shell loads
// and reports that it cannot authenticate instead of hanging.
QtObject {
    id: root

    property bool active: false
    property string config: "login"
    property string configDirectory: ""
    property string user: ""
    final readonly property string message: "PAM is not available on Windows"
    final readonly property bool messageIsError: true
    final readonly property bool responseRequired: false
    final readonly property bool responseVisible: false

    signal completed(int result)
    signal error(int error)
    signal pamMessage

    onActiveChanged: if (active)
        Qt.callLater(root.fail)

    function fail() {
        active = false;
        root.error(1);   // PamError.StartFailed
        root.completed(2);   // PamResult.Error
    }

    function start() {
        Qt.callLater(root.fail);
        return false;
    }

    function abort() {
        active = false;
    }

    function respond(response) {
    }
}
