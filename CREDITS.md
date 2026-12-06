# Credits

Nerdium stands on other people's work. This page lists all of it and the terms each comes under.
The licence texts themselves are in [LICENSE](LICENSE), [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)
and each theme's folder.

## The engine

| Project | Licence | How Nerdium uses it |
| --- | --- | --- |
| [waku](https://github.com/JanDeDobbeleer/waku), Jan De Dobbeleer | MIT | Nerdium is a fork of waku and keeps merging it; its copyright notice is in [LICENSE](LICENSE) |
| [YASB](https://github.com/amnweb/yasb) (and the original [yasb](https://github.com/da-rth/yasb)) | MIT | waku began as a C++ port of YASB; notices in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) |
| [material-color-utilities](https://github.com/material-foundation/material-color-utilities), Google | Apache-2.0 | algorithms used by the colour-scheme feature; notice in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) |
| [Qt 6](https://www.qt.io/) | LGPLv3 | dynamically linked, DLLs shipped unmodified next to the program, replaceable by the user; source: [download.qt.io](https://download.qt.io/official_releases/qt/6.12/) |
| nlohmann-json, GoogleTest (via vcpkg) | MIT, BSD-3-Clause | JSON parsing; tests only |

## APIs and formats Nerdium is compatible with

| Project | Licence | Relationship |
| --- | --- | --- |
| [Quickshell](https://quickshell.org/), outfoxxed | LGPL-3.0 | Nerdium implements a Quickshell-compatible QML API (type, property and signal names) so Quickshell shells run on Windows. The implementation is written independently from the documented API; **no Quickshell source code is included**, and contributions must not copy it ([docs/nerdium/upstream.md](docs/nerdium/upstream.md)). |
| [Omarchy](https://omarchy.org/), Basecamp / David Heinemeier Hansson | MIT | Nerdium reads Omarchy's theme format. "Omarchy" is used only to describe compatibility; Nerdium uses no Omarchy logo as its own and is not endorsed by Basecamp. |

## Themes

Each theme in [themes/](themes/) keeps its author's licence and notice files in its own folder.
Who made which theme, its licence and its source commit: [themes/CREDITS.md](themes/CREDITS.md).
How a theme qualifies for bundling: [themes/README.md](themes/README.md).

## Fonts

[JetBrainsMono Nerd Font](https://github.com/ryanoasis/nerd-fonts) (SIL Open Font License 1.1;
JetBrains Mono by JetBrains, patched by the Nerd Fonts project). Not redistributed: the installer
downloads the pinned release from the Nerd Fonts project for the user.

## Names

Microsoft and Windows are trademarks of Microsoft Corporation; Omarchy of Basecamp. Nerdium is an
independent project, not affiliated with or endorsed by them, by the waku authors or by the
Quickshell authors.
