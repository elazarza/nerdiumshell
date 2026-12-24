# window_frames: the borders and title bars of other programs' windows in the theme's colours.
# dwmapi: DwmSetWindowAttribute; user32: EnumWindows and the window styles.
waku_feature(NAME window_frames
  SOURCES
    frame_painter.h
  WIN32_SOURCES
    win32/frame_painter_win.cpp
  QML_SOURCES
    qml/window_frames.h
    qml/window_frames.cpp
  TESTS
    tests/test_window_frames.cpp
  SYSTEM_LIBS dwmapi user32)
