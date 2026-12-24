# Developing Nerdium

The engine is waku: everything in [docs/building.md](../building.md) and [AGENTS.md](../../AGENTS.md)
applies. This page adds what differs for Nerdium.

## Toolchain

| Tool | How |
| --- | --- |
| Visual Studio 2022 with *Desktop development with C++* (MSVC 14.44, Windows SDK 10.0.26100) | Visual Studio Installer, or Build Tools |
| Qt 6.12.0, `win64_msvc2022_64`, module `qtimageformats` | `pip install "aqtinstall @ git+https://github.com/miurahr/aqtinstall@5a49f2b391ae8ee1d3c0dd87f8b33c1d49a4deb7"` then `python -m aqt install-qt windows desktop 6.12.0 win64_msvc2022_64 -m qtimageformats -O C:\Qt` (released aqtinstall cannot install Qt 6.11+ yet; if a mirror times out, add `--base https://qt.mirror.constant.com/`) |
| vcpkg at `C:\vcpkg` | `git clone https://github.com/microsoft/vcpkg C:\vcpkg` then `C:\vcpkg\bootstrap-vcpkg.bat -disableMetrics` |

The docs use the Build Tools path for `vcvars64.bat`; with Visual Studio Community it is
`C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat`.

### Older Windows SDK

The network code uses `DOT11_AUTH_ALGO_PQC_1X`, which only Windows SDK **10.0.26100.9457** and later
define (the SDK Visual Studio installs and the one winget installs are older). With an older SDK,
define it for the compiler in the same `cmd` as `vcvars64.bat`:

```bat
set CL=/DDOT11_AUTH_ALGO_PQC_1X=12
```

## Build and test

```powershell
$vc = 'C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat'
cmd /c "call `"$vc`" && set VCPKG_ROOT=C:\vcpkg&& cmake --preset x64-release && cmake --build --preset x64-release && ctest --test-dir build\x64-release --output-on-failure -j 8"
```

QML lint (must stay at the baseline in `tools\qmllint-baseline.txt`):
`cmake --build --preset x64-release --target all_qmllint`.

## Package and install your build

```powershell
cmd /c "call `"$vc`" && set VCPKG_ROOT=C:\vcpkg&& cmake --build --preset x64-release --target deploy"
tools\nerdium\package.ps1 -Dist dist\waku -Out out\nerdium -Version dev
powershell -ExecutionPolicy Bypass -File out\nerdium\install.ps1
```

`-Zip` also writes `out\nerdium-<version>-x64.zip` and its `.sha256`.

## Releases

Push a tag `v<major>.<minor>.<patch>`; [`.github/workflows/nerdium-release.yml`](../../.github/workflows/nerdium-release.yml)
builds and tests x64, packages it, and publishes the zip on GitHub Releases (where `install.ps1`
finds it).

## Themes

`tools\theme\sync-themes.ps1` builds `themes\` from `themes\sources.json`;
`tools\theme\check-themes.ps1` enforces the licence policy (CI runs it on every change under
`themes\` and `tools\theme\`). See [themes/README.md](../../themes/README.md).

## Layout of what Nerdium adds

| Path | What |
| --- | --- |
| `install.ps1`, `uninstall.ps1` | the installer |
| `tools/nerdium/` | the `nerdium` command, `package.ps1` |
| `tools/theme/` | `waku-theme` (themes, fonts), `app-themes.ps1` (the theme in Windows and other programs), `sync-themes.ps1`, `check-themes.ps1`, `test-app-themes.ps1` |
| `themes/` | the theme library |
| `examples/nerdium/` | the default config: `shell.qml` and the Nerdium shell in `nerdium/` (Bar, Dock, Menu, Carousel, Monitor, Settings, Icons, Tool); lint it with the `all_qmllint` target |
| `iconpacks/`, `tools/iconpacks/` | the icon packs; the generator and the glyph check |
| `tools/nerdium/sampler.ps1` | the monitor's process sampler |
| `docs/nerdium/`, `docs/agents/`, `skills/nerdium/`, `llms.txt` | documentation |
| `src/quickshell/{x11,i3,services/greetd,services/pam,services/polkit}`, and the types listed at the end of `src/quickshell/README.md` | Quickshell compatibility added by Nerdium |
