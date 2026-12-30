# cyberspace: a folder drawn as a city to fly through (a live wallpaper in the style of a film's
# "cyberspace"). Reads folder listings (names, sizes, dates; bounded), lays them out as towers and
# drawers, and draws them with a small Direct3D 11 renderer of its own into a texture the scene
# graph shows. No dependencies on other features.
waku_feature(
  NAME cyberspace
  SOURCES
    camera.h
    camera.cpp
    city.h
    city.cpp
    scene.h
    scene.cpp
  WIN32_SOURCES
    win32/scene_renderer_win.cpp
  QML_SOURCES
    qml/cyber_scene.h
    qml/cyber_scene.cpp
  TESTS
    tests/test_cyberspace.cpp
  SYSTEM_LIBS
    d3d11
    d3dcompiler
)
