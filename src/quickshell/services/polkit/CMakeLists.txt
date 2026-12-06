# The QML module `Quickshell.Services.Polkit`: the type names of Quickshell's polkit agent, so
# shells with a privilege prompt load. On Windows elevation is UAC, on the secure desktop: the agent
# never registers.
waku_quickshell_qml_module(waku_quickshell_polkit Quickshell.Services.Polkit
  QML_FILES
    AuthFlow.qml
    PolkitAgent.qml)
