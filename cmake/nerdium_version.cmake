# nerdium_version_resource(<target> <description> <file name>): gives a program a Windows version
# resource (cmake/nerdium_version.rc.in) and the Nerdium icon: FileDescription <description>,
# ProductName Nerdium, OriginalFilename <file name>.exe, the version WAKU_VERSION (the release
# workflow passes the tag's). Task Manager lists a program by its FileDescription.
#
# The targets keep their engine names (waku, wakuc, wakukeys); tools/nerdium/package.ps1 ships them
# as nerdium.exe, nerdiumctl.exe and nerdium-keys.exe. MIT allows both; LICENSE ships in the package.
function(nerdium_version_resource target description filename)
  set(NERDIUM_ICON "${PROJECT_SOURCE_DIR}/assets/brand/icons/nerdium.ico")
  set(RC_DESCRIPTION "${description}")
  set(RC_INTERNAL "${filename}")
  set(_rc "${CMAKE_CURRENT_BINARY_DIR}/${target}_version.rc")
  configure_file("${PROJECT_SOURCE_DIR}/cmake/nerdium_version.rc.in" "${_rc}" @ONLY)
  target_sources(${target} PRIVATE "${_rc}")
endfunction()
