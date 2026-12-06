# Nerdows

**A Windows desktop shell that runs Omarchy themes.** Nerdows replaces the Windows taskbar with a
themeable bar written in QML: app icons, virtual desktops, tray, media, Wi-Fi, Bluetooth, volume,
battery and a control center. One command switches the whole look (colours, fonts and wallpaper)
to any [Omarchy](https://omarchy.org/) theme, and it runs shells written for
[Quickshell](https://quickshell.org/).

> Nerdows is based on [waku](https://github.com/JanDeDobbeleer/waku) by Jan De Dobbeleer (MIT) and
> is in active development. It is not affiliated with or endorsed by Omarchy, Basecamp, Quickshell
> or Microsoft. See [Credits and licences](#credits-and-licences).

- [Install](#install) · [First steps](#first-steps) · [Themes](#themes) · [Your bar](#your-bar) ·
  [Commands](#commands) · [Update and uninstall](#update-and-uninstall) ·
  [Troubleshooting](#troubleshooting) · [For AI agents](#for-ai-agents) ·
  [Development](#development) · [Credits and licences](#credits-and-licences)

## Install

Windows 10 22H2 or Windows 11, x64. No admin rights needed; Windows asks once for permission if the
Microsoft Visual C++ runtime is missing.

**One line** (PowerShell):

```powershell
irm https://raw.githubusercontent.com/elazarza/nerdows/main/install.ps1 | iex
```

**Or by hand:** download `nerdows-<version>-x64.zip` from the
[latest release](https://github.com/elazarza/nerdows/releases/latest), unzip it anywhere, and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

The installer:

1. copies Nerdows to `%LOCALAPPDATA%\Programs\Nerdows` and puts it on your PATH;
2. creates your config in `%USERPROFILE%\.config\nerdows` (the default bottom bar);
3. installs JetBrainsMono Nerd Font (the bar's font and icons) for your account;
4. installs and activates the **Hermarchy** theme, including its wallpaper;
5. adds Nerdows to the Start menu, starts it at sign-in, and starts it now.

Options: `-Theme <name>` picks another first theme, `-NoAutostart`, `-NoFonts`, `-NoStart`,
`-Package <zip or folder>` installs from a file you already have, `-Version v0.1.0` a specific
release. Full details: [docs/nerdows/install.md](docs/nerdows/install.md).

While Nerdows runs, the Windows taskbar is hidden; it comes back when Nerdows stops.

## First steps

Open a **new** terminal (so the PATH change applies), then:

```powershell
nerdows doctor            # checks the install, the font, the config and the running bar
nerdows theme catalog     # every theme you can install
nerdows theme install matrix
nerdows theme set hermarchy
nerdows theme wallpaper next
```

Click the Windows mark on the left of the bar for the Start menu (or press the Windows key).

## Themes

Nerdows reads Omarchy themes: Omarchy 4 themes (`colors.toml`, `shell.*.toml`, `backgrounds\`) and
Omarchy 3 themes (`alacritty.toml`). Switching a theme rewrites `theme.qml` (colours, font, sizes),
sets the theme's wallpaper and reloads the bar. Your bar layout is never touched.

`nerdows theme catalog` lists the built-in library in three tiers:

| Tier | What ships with Nerdows | What happens on install |
| --- | --- | --- |
| **bundled** | the whole theme, wallpapers included: their licences allow it | copied, works offline |
| **config + fetch** | the theme's configuration (licensed), not its wallpapers | wallpapers are downloaded from the author's repository |
| **from author** | nothing (the theme has no licence) | the whole theme is downloaded from the author's repository |

Bundled: Hermarchy, Matrix, Outpost, Abyssal Cartographer, Obsidian Circuit, Rosé Pine Moon.
Config + fetch: Osaka Jade, Liftoff, RetroPC, Solitude, Forest Night, Black Turq, Space Monkey,
Sakura Mochi, Tokyo Liftoff, Abstract Black. From author: Lumon, Giants, Coppernight, Akane, IBM,
Felix, Ash, Midnight, Futurism and bjarneo's Matrix.

Any other Omarchy theme works too:

```powershell
nerdows theme install https://github.com/owner/omarchy-something-theme
```

Your own tweaks on top of every theme go in `%USERPROFILE%\.config\nerdows\theme.overrides.toml`:

```toml
fontFamily = "Cascadia Code"
fontSize = 14
```

How themes are chosen and checked, and how to add one: [docs/nerdows/themes.md](docs/nerdows/themes.md).

## Your bar

The bar is `%USERPROFILE%\.config\nerdows\shell.qml`. Save the file and the bar reloads. The default:

```qml
import waku
import waku.widgets
import "widgets"

ShellRoot {
    Panel {
        edge: Panel.Bottom          // Top, Bottom, Left or Right
        thickness: 40
        exclusive: true             // maximised windows stop at the bar
        backdrop: Backdrop.Blur
        content: PanelLayout {
            start:  [ StartButton {}, Workspaces { hideEmpty: true }, Taskbar { iconSize: 18 } ]
            center: [ Clock {} ]
            end:    [ Tray {}, Media {}, Wifi {}, Bluetooth {}, Volume {}, Battery {},
                      Cpu {}, Memory {}, Notifications {}, ControlCenter {} ]
        }
    }
}
```

Built-in widgets: `ActiveLayout`, `Battery`, `Bluetooth`, `Calendar`, `Clock`, `ControlCenter`,
`Cpu`, `GitHub`, `Media`, `Memory`, `Notifications`, `Taskbar`, `Tray`, `Volume`,
`WallpaperGallery`, `Wallpapers`, `Wifi`, `Workspaces`. Your own widgets go in `widgets\`
(`StartButton.qml` is one). `nerdows reset-config` restores the default bar.

Nerdows also runs **Quickshell shells**: copy one into the config home. What maps to Windows and
what cannot: [docs/shells.md](docs/shells.md). Ready-made ports:
[waku-ports](https://github.com/JanDeDobbeleer/waku-ports). Key bindings (`keys.conf`):
[the wakukeys guide](https://github.com/JanDeDobbeleer/waku/wiki/wakukeys).

## Commands

| Command | What it does |
| --- | --- |
| `nerdows start` / `stop` / `restart` | start or stop the shell (stopping brings the taskbar back) |
| `nerdows reload` | reload `shell.qml` and `theme.qml` |
| `nerdows status` | running state and the last config error |
| `nerdows doctor` | check the whole install |
| `nerdows theme catalog` | the theme library, with what is installed and active |
| `nerdows theme install <name or git URL>` | install a theme and switch to it (`-NoSet` to only install) |
| `nerdows theme set <name>` / `list` / `current` | switch, list installed themes, show the active one |
| `nerdows theme wallpaper next` / `previous` / `list` | cycle the active theme's wallpapers |
| `nerdows theme update` / `remove <name>` | update downloaded themes, remove one |
| `nerdows theme fonts` | (re)install JetBrainsMono Nerd Font |
| `nerdows autostart on` / `off` | start at sign-in or not |
| `nerdows taskbar show` / `hide` | the Windows taskbar while Nerdows runs |
| `nerdows config` | open the config folder |
| `nerdows reset-config` | write the default bar again (themes are kept) |
| `nerdows update` | install the latest release |
| `nerdows uninstall` | remove Nerdows (`-RemoveConfig` also deletes your config) |

The engine's own commands (`wakuc tile ...`, `wakuc desktop ...`, `wakuc wallpaper ...`) work too:
[src/app/README.md](src/app/README.md).

## Update and uninstall

```powershell
nerdows update
nerdows uninstall
```

Updating keeps your config, themes and autostart choice. Uninstalling stops Nerdows (the taskbar
comes back) and keeps `%USERPROFILE%\.config\nerdows` unless you pass `-RemoveConfig`.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `nerdows` is not recognised | open a new terminal; or run `%LOCALAPPDATA%\Programs\Nerdows\bin\nerdows.cmd` |
| An icon shows as an empty box | `nerdows theme fonts`, then `nerdows restart` (fonts are read at start) |
| Windows sit under the bar | the panel needs `exclusive: true`; re-maximise windows that were open before |
| The bar is gone after an edit | `nerdows status` shows the QML error; the previous bar keeps running until the file loads |
| The wallpaper changes back | a work or school policy sets it; ask your IT team |
| The taskbar stays hidden after a crash | `nerdows taskbar show`, or start and stop Nerdows once |

`nerdows doctor` checks all of these.

## For AI agents

Agents installing, configuring or extending Nerdows: read [docs/agents/README.md](docs/agents/README.md)
(also linked from [llms.txt](llms.txt)). It has the exact commands, what each one verifies, the file
layout, and what an agent must leave to the user. Claude Code users can add the skills:

```
claude plugin marketplace add elazarza/nerdows
claude plugin install nerdows@nerdows
```

## Development

Build from source with Visual Studio 2022 (C++ workload), Qt 6.12 and vcpkg:
[docs/nerdows/development.md](docs/nerdows/development.md). Contributor rules: [AGENTS.md](AGENTS.md).
How Nerdows stays in step with waku and Quickshell: [docs/nerdows/upstream.md](docs/nerdows/upstream.md).

Under the hood the engine keeps waku's names (`waku.exe`, `wakuc.exe`, `import waku`), so upstream
waku changes merge cleanly every day; `nerdows` is the front door.

## Credits and licences

Nerdows is MIT licensed ([LICENSE](LICENSE)); every author's notice is kept.

- **[waku](https://github.com/JanDeDobbeleer/waku)** by Jan De Dobbeleer, MIT: the engine Nerdows is
  built on. waku began as a port of [YASB](https://github.com/amnweb/yasb) (MIT).
- **[Quickshell](https://quickshell.org/)** by outfoxxed, LGPL-3.0: Nerdows implements a
  Quickshell-compatible QML API so Quickshell shells run on Windows. No Quickshell source code is
  included.
- **[Omarchy](https://omarchy.org/)** by Basecamp / David Heinemeier Hansson, MIT: Nerdows reads
  Omarchy's theme format. "Omarchy" is used only to say which themes Nerdows can run.
- **Themes**: each theme keeps its author's licence in its own folder; summary in
  [themes/CREDITS.md](themes/CREDITS.md).
- **Qt 6** (LGPLv3, dynamically linked and unmodified) and the other build and runtime dependencies:
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Everything in one place: [CREDITS.md](CREDITS.md).
- **JetBrainsMono Nerd Font** (SIL OFL 1.1) is downloaded by the installer from the Nerd Fonts
  release, not redistributed here.
