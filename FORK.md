# This fork

A fork of [JanDeDobbeleer/waku](https://github.com/JanDeDobbeleer/waku) that adds Omarchy themes, a
taskbar-style bottom bar and more of Quickshell's API, and keeps itself in step with both upstreams.
Everything upstream documents still applies; this file lists only what is different.

## What it adds

| Area | Where | Notes |
| --- | --- | --- |
| Omarchy themes | [`tools/theme`](tools/theme) | `waku-theme install <git url>` / `set <name>`: theme.qml, wallpaper and font from an Omarchy theme |
| Bottom bar | [`examples/omarchy`](examples/omarchy) | Replaces the Windows taskbar: Start button, desktops, app icons, clock, tray, Wi-Fi, ... |
| Quickshell modules | `src/quickshell/{x11,i3,services/greetd,services/pam,services/polkit}` | Load on Windows; see `docs/shells.md` for what each does |
| Quickshell types | `src/quickshell/README.md` (bottom rows of the type table) | Socket/SocketServer, ColorQuantizer, EasingCurve, PwNodePeakMonitor, BackgroundEffect, ScreencopyView, WlSessionLock, HyprlandWindow, ... |

Quickshell is LGPL-3.0 and waku is MIT: the ports here are written from Quickshell's documented
API, not copied from its source.

## Keeping up with upstream

Two workflows run daily from `main`:

- **fork-sync** merges `JanDeDobbeleer/waku` `main` and pushes it, or opens an `upstream-sync`
  issue on a conflict. Upstream changes its workflow files often and `GITHUB_TOKEN` may not push
  those: add a **`SYNC_TOKEN`** secret (fine-grained token on this repository, Contents and
  Workflows read/write).
- **quickshell-watch** diffs Quickshell's `master` against `.github/quickshell-upstream.txt` and
  opens a `quickshell-sync` issue listing the new commits, the modules they touch and every QML API
  change. With an **`ANTHROPIC_API_KEY`** secret, Claude also attempts the port and opens a draft
  PR, which `build.yml` builds and tests.

Upstream's own `release`, `wiki`, `issue-analysis` and `issue-implement` workflows need upstream's
secrets and accounts; disable them in this fork's Actions tab.

## Building locally

As in `docs/building.md`, with Visual Studio 2022 Community instead of Build Tools:
`C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat`.

Upstream's network code uses `DOT11_AUTH_ALGO_PQC_1X`, which only Windows SDK **10.0.26100.9457**
and later define (the SDK that ships with Visual Studio and the one winget installs are older). With
an older SDK, define it for the compiler before building, in the same `cmd` as `vcvars64.bat`:

```bat
set CL=/DDOT11_AUTH_ALGO_PQC_1X=12
```
