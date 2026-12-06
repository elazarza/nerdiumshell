# The QML module `Quickshell.Services.Pam`: the type names of Quickshell's PAM client, so lock
# screen shells load. Windows has no PAM: start() fails with PamError.StartFailed. Lock screens use
# WlSessionLock, which hands locking (and the password check) to the Windows lock screen.
waku_quickshell_qml_module(waku_quickshell_pam Quickshell.Services.Pam
  QML_FILES
    PamContext.qml
  SINGLETONS
    PamError.qml
    PamResult.qml)
