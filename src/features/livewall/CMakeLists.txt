# livewall: live wallpapers, ported from github.com/elazarza/wallrotate. Windows in the desktop
# layer (a WorkerW, above the wallpaper and below the desktop icons) that pause while nobody can
# see them (covered, locked, display off, fullscreen or presentation, battery when chosen), and a
# looping video item decoded by Media Foundation on the graphics card. No dependencies on other
# features.
waku_feature(
  NAME livewall
  SOURCES
    desktop_layer.h
    live_wall_rules.h
    live_wall_rules.cpp
    video_engine.h
  WIN32_SOURCES
    win32/desktop_layer_win.cpp
    win32/video_engine_win.cpp
  QML_SOURCES
    qml/live_wall_service.h
    qml/live_wall_service.cpp
    qml/video_background.h
    qml/video_background.cpp
  QML_FILES
    qml/DesktopWindow.qml
  TESTS
    tests/test_live_wall.cpp
  SYSTEM_LIBS
    d3d11
    dxgi
    dwmapi
    mf
    mfplat
    mfuuid
    ole32
    oleaut32
    shell32
    user32
    wtsapi32
)
