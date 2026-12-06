# NerdiumShell

**Nerdium for short: a Windows desktop shell that runs Omarchy themes.** Nerdium replaces the Windows taskbar with a
themeable bar written in QML: app icons, virtual desktops, tray, media, Wi-Fi, Bluetooth, volume,
battery and a control center. One command switches the whole look (colours, fonts and wallpaper)
to any [Omarchy](https://omarchy.org/) theme, and it runs shells written for
[Quickshell](https://quickshell.org/).

> Nerdium is based on [waku](https://github.com/JanDeDobbeleer/waku) by Jan De Dobbeleer (MIT) and
> is in active development. It is not affiliated with or endorsed by Omarchy, Basecamp, Quickshell
> or Microsoft. See [Credits and licences](#credits-and-licences).

![Nerdium with the Abstract Black theme](docs/screenshots/abstract-black.jpg)

| Hermarchy | Matrix |
| --- | --- |
| ![Hermarchy](docs/screenshots/hermarchy.jpg) | ![Matrix](docs/screenshots/matrix.jpg) |
| **Outpost** | **Rosé Pine Moon** |
| ![Outpost](docs/screenshots/outpost.jpg) | ![Rosé Pine Moon](docs/screenshots/rose-pine-moon.jpg) |

| The bar | Control center | Calendar |
| --- | --- | --- |
| ![The bar](docs/screenshots/bar.png) | ![Control center](docs/screenshots/control-center.png) | ![Calendar](docs/screenshots/calendar.png) |

<sub>Screenshots use stand-in app and tray icons. Themes: Abstract Black by devSviat, Hermarchy by
archer-clawbot, Matrix by BVisagie, Outpost by simoz, Rosé Pine Moon by Memnoc (wallpapers by fvrests
and ng-hai, CC0); all credits in [themes/CREDITS.md](themes/CREDITS.md).</sub>

- [Install](#install) · [For AI agents](#for-ai-agents) · [First steps](#first-steps) ·
  [Themes](#themes) · [Your bar](#your-bar) · [Commands](#commands) ·
  [Update and uninstall](#update-and-uninstall) · [Troubleshooting](#troubleshooting) ·
  [Community](#community) · [Development](#development) · [Credits and licences](#credits-and-licences)

## Install

Windows 10 22H2 or Windows 11, x64. No admin rights needed; Windows asks once for permission if the
Microsoft Visual C++ runtime is missing.

**One line** (PowerShell):

```powershell
irm https://raw.githubusercontent.com/elazarza/nerdiumshell/main/install.ps1 | iex
```

**Or by hand:** download `nerdium-<version>-x64.zip` from the
[latest release](https://github.com/elazarza/nerdiumshell/releases/latest), unzip it anywhere, and run:

```powershell
powershell -ExecutionPolicy Bypass -File .\install.ps1
```

The installer:

1. copies Nerdium to `%LOCALAPPDATA%\Programs\Nerdium` and puts it on your PATH;
2. creates your config in `%USERPROFILE%\.config\nerdium` (the default bottom bar);
3. installs JetBrainsMono Nerd Font (the bar's font and icons) for your account;
4. installs and activates the **Hermarchy** theme, including its wallpaper;
5. adds Nerdium to the Start menu, starts it at sign-in, and starts it now.

Options: `-Theme <name>` picks another first theme, `-NoAutostart`, `-NoFonts`, `-NoStart`,
`-Package <zip or folder>` installs from a file you already have, `-Version v0.1.0` a specific
release. Full details: [docs/nerdium/install.md](docs/nerdium/install.md).

While Nerdium runs, the Windows taskbar is hidden; it comes back when Nerdium stops.

### For AI agents

Instructions for an AI agent (Claude Code, Codex, Cursor, ...) installing or operating Nerdium on a
user's PC. The long form is [docs/agents/README.md](docs/agents/README.md).

1. **Ask first.** Installing hides the Windows taskbar, sets the wallpaper, installs a font, changes
   the user PATH and, unless `-NoAutostart`, starts Nerdium at sign-in. Get the user's yes, and ask
   about autostart separately.
2. **No elevation.** Everything is per user. If the Microsoft Visual C++ runtime is missing, Windows
   shows a UAC prompt that **only the user** can approve: tell them to expect it, never try to
   approve or bypass it.
3. **Install** (PowerShell; from a POSIX shell wrap it in `powershell -NoProfile -Command "..."`):

   ```powershell
   irm https://raw.githubusercontent.com/elazarza/nerdiumshell/main/install.ps1 -OutFile $env:TEMP\nerdium-install.ps1
   powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\nerdium-install.ps1 -NoAutostart
   ```

   Success ends with `Nerdium <version> is installed.`; a failure throws with the reason.
4. **Verify.** Until a new shell starts, call the command by full path:

   ```powershell
   & "$env:LOCALAPPDATA\Programs\Nerdium\bin\nerdium.cmd" doctor
   ```

   Every line must say `ok` (exit code 0), and the running line must end in `error=none`. Each
   `FAIL` line prints its fix.
5. **Operate** with `nerdium theme catalog | install <name> | set <name>`, `nerdium status`,
   `nerdium reload`, `nerdium stop`. The bar is `%USERPROFILE%\.config\nerdium\shell.qml` (saving
   reloads it; keep `exclusive: true` on the panel). Never edit the generated `theme.qml`; put
   tweaks in `theme.overrides.toml` and run `nerdium theme apply`.
6. **Report honestly.** Say what you verified (doctor output, a screenshot of the bar) and what you
   could not ("not checked visually"). A wallpaper reset by a work policy is not yours to fix.
7. **Licences.** Do not bundle theme wallpapers without a proven licence (`themes/README.md`), and do
   not copy Quickshell source code (`docs/nerdium/upstream.md`).

Skills for Claude Code (`nerdium` to install and operate, `waku-shell` to build or port a shell):

```
claude plugin marketplace add elazarza/nerdiumshell
claude plugin install nerdium@nerdium
```

Other agents: [llms.txt](llms.txt) indexes the docs; [skills/nerdium/SKILL.md](skills/nerdium/SKILL.md)
is plain Markdown any agent can follow.

## First steps

Open a **new** terminal (so the PATH change applies), then:

```powershell
nerdium doctor            # checks the install, the font, the config and the running bar
nerdium theme catalog     # every theme you can install
nerdium theme install matrix
nerdium theme set hermarchy
nerdium theme wallpaper next
```

Click the Windows mark on the left of the bar for the Start menu (or press the Windows key).

## Themes

Nerdium reads Omarchy themes: Omarchy 4 themes (`colors.toml`, `shell.*.toml`, `backgrounds\`) and
Omarchy 3 themes (`alacritty.toml`). Switching a theme rewrites `theme.qml` (colours, font, sizes),
sets the theme's wallpaper and reloads the bar. Your bar layout is never touched.

`nerdium theme catalog` lists the built-in library in three tiers:

| Tier | What ships with Nerdium | What happens on install |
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
nerdium theme install https://github.com/owner/omarchy-something-theme
```

Your own tweaks on top of every theme go in `%USERPROFILE%\.config\nerdium\theme.overrides.toml`:

```toml
fontFamily = "Cascadia Code"
fontSize = 14
```

How themes are chosen and checked, and how to add one: [docs/nerdium/themes.md](docs/nerdium/themes.md).

## Your bar

The bar is `%USERPROFILE%\.config\nerdium\shell.qml`. Save the file and the bar reloads. The default:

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
(`StartButton.qml` is one). `nerdium reset-config` restores the default bar.

Nerdium also runs **Quickshell shells**: copy one into the config home. What maps to Windows and
what cannot: [docs/shells.md](docs/shells.md). Ready-made ports:
[waku-ports](https://github.com/JanDeDobbeleer/waku-ports). Key bindings (`keys.conf`):
[the wakukeys guide](https://github.com/JanDeDobbeleer/waku/wiki/wakukeys).

## Commands

| Command | What it does |
| --- | --- |
| `nerdium start` / `stop` / `restart` | start or stop the shell (stopping brings the taskbar back) |
| `nerdium reload` | reload `shell.qml` and `theme.qml` |
| `nerdium status` | running state and the last config error |
| `nerdium doctor` | check the whole install |
| `nerdium theme catalog` | the theme library, with what is installed and active |
| `nerdium theme install <name or git URL>` | install a theme and switch to it (`-NoSet` to only install) |
| `nerdium theme set <name>` / `list` / `current` | switch, list installed themes, show the active one |
| `nerdium theme wallpaper next` / `previous` / `list` | cycle the active theme's wallpapers |
| `nerdium theme update` / `remove <name>` | update downloaded themes, remove one |
| `nerdium theme search [term]` | community themes on GitHub (topics `nerdium-theme`, `omarchy-theme`) |
| `nerdium theme new <name>` | start a theme of your own from the template |
| `nerdium theme fonts` | (re)install JetBrainsMono Nerd Font |
| `nerdium autostart on` / `off` | start at sign-in or not |
| `nerdium taskbar show` / `hide` | the Windows taskbar while Nerdium runs |
| `nerdium config` | open the config folder |
| `nerdium reset-config` | write the default bar again (themes are kept) |
| `nerdium update` | install the latest release |
| `nerdium uninstall` | remove Nerdium (`-RemoveConfig` also deletes your config) |

The engine's own commands (`wakuc tile ...`, `wakuc desktop ...`, `wakuc wallpaper ...`) work too:
[src/app/README.md](src/app/README.md).

## Update and uninstall

```powershell
nerdium update
nerdium uninstall
```

Updating keeps your config, themes and autostart choice. Uninstalling stops Nerdium (the taskbar
comes back) and keeps `%USERPROFILE%\.config\nerdium` unless you pass `-RemoveConfig`.

## Troubleshooting

| Symptom | Fix |
| --- | --- |
| `nerdium` is not recognised | open a new terminal; or run `%LOCALAPPDATA%\Programs\Nerdium\bin\nerdium.cmd` |
| An icon shows as an empty box | `nerdium theme fonts`, then `nerdium restart` (fonts are read at start) |
| Windows sit under the bar | the panel needs `exclusive: true`; re-maximise windows that were open before |
| The bar is gone after an edit | `nerdium status` shows the QML error; the previous bar keeps running until the file loads |
| The wallpaper changes back | a work or school policy sets it; ask your IT team |
| The taskbar stays hidden after a crash | `nerdium taskbar show`, or start and stop Nerdium once |

`nerdium doctor` checks all of these.

## Community

Nerdium's themes come from its users. Make one, share it, get it into the library:

```powershell
nerdium theme new my-theme      # a theme folder from the template
nerdium theme install .\my-theme
nerdium theme search            # community themes on GitHub (topic: nerdium-theme)
```

- [Theme guide](docs/community/theme-guide.md): the files, the palette keys, wallpaper licences,
  sharing with the `nerdium-theme` topic.
- [Discussions](https://github.com/elazarza/nerdiumshell/discussions): show off your desktop in
  *Show and tell*, ask in *Q&A*, suggest in *Ideas*.
- [Submit a theme](https://github.com/elazarza/nerdiumshell/issues/new?template=theme-submission.yml)
  for the built-in library; how it is reviewed: [docs/community](docs/community/README.md).
- [Contributing](CONTRIBUTING.md) and the [code of conduct](CODE_OF_CONDUCT.md).

## Development

Build from source with Visual Studio 2022 (C++ workload), Qt 6.12 and vcpkg:
[docs/nerdium/development.md](docs/nerdium/development.md). Contributor rules: [AGENTS.md](AGENTS.md).
How Nerdium stays in step with waku and Quickshell: [docs/nerdium/upstream.md](docs/nerdium/upstream.md).

Under the hood the engine keeps waku's names (`waku.exe`, `wakuc.exe`, `import waku`), so upstream
waku changes merge cleanly every day; `nerdium` is the front door.

## Credits and licences

NerdiumShell (Nerdium) is MIT licensed ([LICENSE](LICENSE)); every author's notice is kept.

- **[waku](https://github.com/JanDeDobbeleer/waku)** by Jan De Dobbeleer, MIT: the engine Nerdium is
  built on. waku began as a port of [YASB](https://github.com/amnweb/yasb) (MIT).
- **[Quickshell](https://quickshell.org/)** by outfoxxed, LGPL-3.0: Nerdium implements a
  Quickshell-compatible QML API so Quickshell shells run on Windows. No Quickshell source code is
  included.
- **[Omarchy](https://omarchy.org/)** by Basecamp / David Heinemeier Hansson, MIT: Nerdium reads
  Omarchy's theme format. "Omarchy" is used only to say which themes Nerdium can run.
- **Themes**: each theme keeps its author's licence in its own folder; summary in
  [themes/CREDITS.md](themes/CREDITS.md).
- **Qt 6** (LGPLv3, dynamically linked and unmodified) and the other build and runtime dependencies:
  [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Everything in one place: [CREDITS.md](CREDITS.md).
- **JetBrainsMono Nerd Font** (SIL OFL 1.1) is downloaded by the installer from the Nerd Fonts
  release, not redistributed here.
