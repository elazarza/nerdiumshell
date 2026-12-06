# The QML module `Quickshell.Services.Greetd`: the type names of Quickshell's greetd client, so
# greeter shells load. Windows signs in on its own secure desktop: `available` is false and every
# request reports error().
waku_quickshell_qml_module(waku_quickshell_greetd Quickshell.Services.Greetd
  SINGLETONS
    Greetd.qml
    GreetdState.qml)
