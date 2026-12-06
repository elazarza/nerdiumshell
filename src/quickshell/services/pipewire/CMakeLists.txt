# The QML module `Quickshell.Services.Pipewire`: Pipewire, PwNode and the trackers over the audio
# services (default output and input, the per-app sessions), PwNodePeakMonitor over the endpoint
# meter (AudioPeakMeter) and the enums.
waku_quickshell_qml_module(waku_quickshell_pipewire Quickshell.Services.Pipewire
  QML_FILES
    PwLink.qml
    PwLinkGroup.qml
    PwNode.qml
    PwNodeAudio.qml
    PwNodeLinkTracker.qml
    PwNodePeakMonitor.qml
    PwObjectTracker.qml
  SINGLETONS
    Pipewire.qml
    PwAudioChannel.qml
    PwLinkState.qml
    PwNodeType.qml
  DEPENDENCIES waku waku.services)
