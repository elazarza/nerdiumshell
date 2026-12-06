import QtQuick

// Quickshell.Services.Polkit's AuthFlow, so type annotations in a shell resolve. Nothing creates
// one on Windows: PolkitAgent never registers (UAC owns elevation prompts).
QtObject {
    final readonly property string message: ""
    final readonly property string iconName: ""
    final readonly property string actionId: ""
    final readonly property string cookie: ""
    final readonly property list<QtObject> identities: []
    property QtObject selectedIdentity: null
    final readonly property bool isResponseRequired: false
    final readonly property string inputPrompt: ""
    final readonly property bool responseVisible: false
    final readonly property string supplementaryMessage: ""
    final readonly property bool supplementaryIsError: false
    final readonly property bool isCompleted: false
    final readonly property bool isSuccessful: false
    final readonly property bool isCancelled: false
    final readonly property bool failed: false

    signal authenticationSucceeded
    signal authenticationFailed
    signal authenticationRequestCancelled

    function submit(value) {
    }

    function cancelAuthenticationRequest() {
    }
}
