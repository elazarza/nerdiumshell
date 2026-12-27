<p align="center">
  <picture>
    <source media="(prefers-color-scheme: light)" srcset="assets/brand/wordmark/wordmark-light.svg">
    <img alt="NerdiumShell" src="assets/brand/wordmark/wordmark-dark.svg" width="520">
  </picture>
</p>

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

**Aurum Prism**, made for Nerdium (`nerdium theme install aurum-prism`): gold glass over a violet
night. The bar and the dock are cut glass that light sweeps across under the cursor, with a live
wallpaper. [Its page](themes/nerdium/aurum-prism/README.md).

![Aurum Prism](docs/screenshots/aurum-prism.jpg)

![The light running across the Aurum Prism dock](docs/screenshots/aurum-prism-dock.gif)

**Aurora Veil**, made for Nerdium (`nerdium theme install aurora-veil`): the northern lights inside
frosted polar ice. Two veils of aurora drift through the bar and the dock and flare up under the
cursor, over a live wallpaper of a frozen fjord. [Its page](themes/nerdium/aurora-veil/README.md).

![Aurora Veil](docs/screenshots/aurora-veil.jpg)

![The aurora drifting through the Aurora Veil dock](docs/screenshots/aurora-veil-dock.gif)

![The Aurora Veil live wallpaper: the curtains sway over the frozen fjord](docs/screenshots/aurora-veil-live.gif)

| The Nerdium menu | Theme picker |
| --- | --- |
| ![The Nerdium menu](docs/screenshots/menu.png) | ![Theme picker](docs/screenshots/theme-picker.jpg) |

| The bar | Control center | Calendar |
| --- | --- | --- |
| ![The bar](docs/screenshots/bar.png) | ![Control center](docs/screenshots/control-center.png) | ![Calendar](docs/screenshots/calendar.png) |

**The floating dock**: the bar on top, a macOS-style dock below, with icons that grow under the
cursor and an optional auto-hide (only while a window is maximised, if you like). **Dynamic Glass**
(Appearance > Dock > Dock Style) makes it clear glass in the colours of any theme, with light
drifting through it.

![The floating dock with the bar on top](docs/screenshots/floating-dock.jpg)

| The dock | What's playing |
| --- | --- |
| ![The floating dock](docs/screenshots/dock.png) | ![The media panel](docs/screenshots/media.png) |

<sub>Screenshots use stand-in app and tray icons; the floating-dock shots show built-in Windows apps. Themes: Abstract Black by devSviat, Hermarchy by
archer-clawbot, Matrix by BVisagie, Outpost by simoz, Rosé Pine Moon by Memnoc (wallpapers by fvrests
and ng-hai, CC0); all credits in [themes/CREDITS.md](themes/CREDITS.md).</sub>

- [Install](#install) · [For AI agents](#for-ai-agents) · [First steps](#first-steps) ·
  [Themes](#themes) · [The Nerdium menu](#the-nerdium-menu) · [Live wallpapers](#live-wallpapers) · [Your bar](#your-bar) · [Commands](#commands) ·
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
4. installs and activates the **Abstract Black** theme, including its wallpapers (downloaded from
   its author's repository);
5. adds Nerdium to the Start menu, starts it at sign-in, and starts it now.

A first install adds one to an anonymous count (`site` or `github`, nothing else); `-NoCount` skips it.

Options: `-Theme <name>` picks another first theme, `-NoAutostart`, `-NoFonts`, `-NoStart`, `-NoCount`,
`-Package <zip or folder>` installs from a file you already have, `-Version v0.1.0` a specific
release. Full details: [docs/nerdium/install.md](docs/nerdium/install.md).

While Nerdium runs, the Windows taskbar is hidden; it comes back when Nerdium stops.

### For AI agents

Using Claude Code, Codex, Cursor or another agent? Copy a prompt (the copy button on the right of the
box) and paste it into your agent. The long form is [docs/agents/README.md](docs/agents/README.md).

**Install Nerdium for me:**

```text
Install NerdiumShell (Nerdium), a Windows desktop shell that runs Omarchy themes, on this PC. Its
repository is https://github.com/elazarza/nerdiumshell.

Rules:
1. Ask me before installing. Tell me it hides the Windows taskbar while it runs, sets the wallpaper,
   installs a font for my account and changes my user PATH. Ask separately whether it should start
   when I sign in.
2. Never run anything elevated. If Windows shows a permission (UAC) prompt for the Microsoft Visual
   C++ runtime, tell me to approve it myself; never approve or bypass it.
3. Install with PowerShell (from a POSIX shell, wrap each line in powershell -NoProfile -Command "..."):
     irm https://raw.githubusercontent.com/elazarza/nerdiumshell/main/install.ps1 -OutFile $env:TEMP\nerdium-install.ps1
     powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\nerdium-install.ps1 -NoAutostart
   (leave out -NoAutostart only if I said yes to starting at sign-in). Success ends with
   "Nerdium <version> is installed."
4. Verify, calling the command by full path until a new shell starts:
     & "$env:LOCALAPPDATA\Programs\Nerdium\bin\nerdium.cmd" doctor
   Every line must say "ok" and the running line must end in "error=none"; each FAIL line prints
   its fix. Take a screenshot of the bar if you can.
5. Tell me what you verified and what you could not. Then show me how to open the Nerdium menu:
   Win+Alt+Space, the NerdiumShell button in the control center, or a right click on Start.
Full guide: https://github.com/elazarza/nerdiumshell/blob/main/docs/agents/README.md
```

**Make a theme with me and share it:**

```text
Help me make a theme for NerdiumShell (Nerdium) on Windows and share it with the community. A Nerdium
theme is an Omarchy theme. Guide: https://github.com/elazarza/nerdiumshell/blob/main/docs/community/theme-guide.md

1. Ask me what I want: a mood, colours, a wallpaper or a picture to take the palette from, light or
   dark, how transparent the bar should be.
2. Run `nerdium theme new <name>` in a folder I choose. Fill in colors.toml (accent, background,
   lighter_background, foreground, selection, muted, red, green, yellow and the rest), shell.bar.toml
   and shell.popups.toml. Check contrast: text must read clearly on background and on
   lighter_background.
3. Wallpapers go in backgrounds\ (1-name.png, 2-name.png, ...). Only use images I made, images you
   generate for me, or images under a licence that allows sharing (CC0, CC BY, MIT). Never take
   images from wallpaper sites or search results. Credit every image in the README (file, author,
   source, licence).
4. Try it: `nerdium theme install <folder>`; after a change `nerdium theme remove <name>`, then
   install again. Show me a screenshot and adjust until I am happy.
5. Fill in README.md and LICENSE (MIT unless I choose otherwise) with my name.
6. Share it, asking before each step that publishes anything: create a GitHub repository named
   omarchy-<name>-theme, push it, add the topics nerdium-theme and omarchy-theme, add a preview.png
   screenshot, and post it in https://github.com/elazarza/nerdiumshell/discussions/categories/show-and-tell.
   If I want it in Nerdium's built-in library, open
   https://github.com/elazarza/nerdiumshell/issues/new?template=theme-submission.yml with the
   licence of the configuration and of every wallpaper.
```

**Change my setup** (anything the Nerdium menu can do, from a sentence):

```text
I use NerdiumShell (Nerdium) on Windows. Change my setup as I describe below. Settings live in
%USERPROFILE%\.config\nerdium\nerdium.json (bar position/style/size/indicators, dock position and
merge with the bar, icon pack, background rotation, menu hotkey); edit that file and the bar updates
by itself. Themes: `nerdium theme catalog`, `nerdium theme install <name>`, `nerdium theme set <name>`.
Never edit theme.qml (it is generated); put theme tweaks in theme.overrides.toml and run
`nerdium theme apply`. After a change run `nerdium status` (it must end in error=none) and tell me
what changed. Reference: https://github.com/elazarza/nerdiumshell/blob/main/docs/agents/README.md

What I want:
```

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
nerdium theme set abstract-black
nerdium theme wallpaper next
```

Click the Windows mark on the left of the bar for the Start menu (or press the Windows key). Press
**Win+Alt+Space** (or right-click the Windows mark) for the [Nerdium menu](#the-nerdium-menu).

## Themes

Nerdium reads Omarchy themes: Omarchy 4 themes (`colors.toml`, `shell.*.toml`, `backgrounds\`) and
Omarchy 3 themes (`alacritty.toml`). Switching a theme rewrites `theme.qml` (colours, font, sizes),
sets the theme's wallpaper and reloads the bar. Your bar layout is never touched.

`nerdium theme catalog` lists the built-in library:

| Tier | What ships with Nerdium | What happens on install |
| --- | --- | --- |
| **nerdium** | themes made for Nerdium in this repository, wallpapers included | copied, works offline |
| **bundled** | the whole theme, wallpapers included: their licences allow it | copied, works offline |
| **config + fetch** | the theme's configuration (licensed), not its wallpapers | wallpapers are downloaded from the author's repository |
| **from author** | nothing (the theme has no licence) | the whole theme is downloaded from the author's repository |

Made for Nerdium, pictured at the top: **Aurum Prism** (`nerdium theme install aurum-prism`,
[its page](themes/nerdium/aurum-prism/README.md)) and **Aurora Veil**
(`nerdium theme install aurora-veil`, [its page](themes/nerdium/aurora-veil/README.md)).

Bundled: Hermarchy, Matrix, Outpost, Abyssal Cartographer, Obsidian Circuit, Rosé Pine Moon.
Config + fetch: Osaka Jade, Liftoff, RetroPC, Solitude, Forest Night, Black Turq, Space Monkey,
Sakura Mochi, Tokyo Liftoff, Abstract Black. From author: Lumon, Giants, Coppernight, Akane, IBM,
Felix, Ash, Midnight, Futurism and bjarneo's Matrix.

Every theme of [Omarchy's catalogue](https://themes.omarchy.org) is in the menu too (**Install → Theme**,
with previews, a search and colour filters) and installs by name; any other Omarchy theme works by
its address:

```powershell
nerdium theme install snow
nerdium theme install https://github.com/owner/omarchy-something-theme
```

Your own tweaks on top of every theme go in `%USERPROFILE%\.config\nerdium\theme.overrides.toml`:

```toml
fontFamily = "Cascadia Code"
fontSize = 14
```

How themes are chosen and checked, and how to add one: [docs/nerdium/themes.md](docs/nerdium/themes.md).

## The Nerdium menu

**Win+Alt+Space**, the **NerdiumShell** button in the control center, or a **right click on Start**
opens the Nerdium menu, Omarchy style, in your theme's colours:

| Menu | Inside |
| --- | --- |
| Apps | search and start any app |
| Appearance | **Theme** and **Background** pickers (big preview cards), **Background Rotation** (a timer, a different picture per screen, shuffle, add your own), **Font**, **Icons** (Fluent, Classic, Nerd, Text), **Menu Bar** (position top/bottom/left/right, opaque/glassy/clear, size, which indicators and the clock format), **Dock** (merged into the bar like the Windows taskbar, a separate dock on any edge, or a floating macOS-style dock with magnified icons and auto-hide, plain or in Dynamic Glass; icon size; grouping by app or program; a window picker with live previews), **App Windows** (the theme in Windows' dark/light mode and accent colour, window borders and title bars, Windows Terminal and VS Code, a switch for each) |
| Monitor | a btop-style system monitor: CPU and every core, memory, disks, network, processes |
| Trigger, Setup, Install, Remove, Update, Learn, System | screenshot and toggles, start at sign-in and config files, themes and fonts, updates, docs, lock / sleep / restart / shut down |

On the bar, the **keyboard language** (`EN`) switches layouts with a click, and **app icons** group
by app: click one with several windows to pick from live previews. Many windows scroll, with
arrows, instead of running under the clock.

The **dock** works like the macOS one: drag an icon to move it and the others slide aside live; add
**dividers** to group icons (right-click an app, *Add divider after*) and drag one up or down (or the
line after Start) to resize the dock to any size. Hovering an app shows live previews of its windows,
a right click shows its full Windows jump list (pinned and recent files, its own sections and tasks),
and files dropped on an icon open with that app. A dot marks an open app, a short line the one in
front.

## Live wallpapers

Nerdium brings in the features of [WallRotate](https://github.com/elazarza/wallrotate):

- **Animated backgrounds**: GIFs and videos (`mp4` `m4v` `mov` `wmv` `avi` `mkv` `webm`) played
  behind the desktop icons, decoded by Windows on the graphics card and never cached in memory.
  *Off*, *Mixed* (each screen animates with a chance, about one in three) or *Only animated*; GIFs
  and videos can each be switched off, and with a folder of your own only files under an `animated`
  folder animate.
- **They stop when nobody can see them**: a window covering the screen, a fullscreen app or
  presentation mode, the lock screen, the display off and, if you choose, battery power. A covered
  animation costs nothing.
- **Pick one yourself**: a theme's animated backgrounds (in its `backgrounds\animated\` folder,
  each with a still of the same name as its thumbnail) are in the **Background** picker, marked
  *animated*; picking one plays it on every screen even with the rotation's animated mode off,
  until you pick a still (or, from the command line, `waku-theme wallpaper set <video>`).
- **Rotation**: a different wallpaper on every screen from a shuffled playlist that never repeats a
  picture across screens; every few minutes to every day, and **Win+Ctrl+R** for the next one now.
  Previous wallpapers, change just one screen, pin screens out of the rotation, and see what each
  screen shows. Pictures come from your theme or from a folder of your own (subfolders included).
- **Menu**: *Appearance > Background Rotation* has all of it; from the command line,
  `nerdium background next | previous | screen <n> | show | folder <path>|pick|theme`.

Live wallpapers run in a process of their own (`nerdium.exe` with `nerdium\desktop` as its config),
started only while they are on. Running WallRotate at the same time would fight over the wallpaper:
quit it (`wallrotate --quit`) when Nerdium takes over.

The choices are saved in `%USERPROFILE%\.config\nerdium\nerdium.json`, which you can also edit by
hand. Everything about the menu, its settings, the rotator, icon packs and the monitor:
[docs/nerdium/menu.md](docs/nerdium/menu.md).

## Your bar

The bar is built by the Nerdium shell (the `nerdium` folder in your config, replaced on update) and
set up from the menu. `%USERPROFILE%\.config\nerdium\shell.qml` just loads it:

```qml
import "nerdium" as Nerdium

Nerdium.Shell {}
```

To build a bar of your own, replace `shell.qml` with any waku shell. Built-in widgets:
`ActiveLayout`, `Battery`, `Bluetooth`, `Calendar`, `Clock`, `ControlCenter`, `Cpu`, `GitHub`,
`Media`, `Memory`, `Notifications`, `Taskbar`, `Tray`, `Volume`, `WallpaperGallery`, `Wallpapers`,
`Wifi`, `Workspaces`; your own go in `widgets\`. `nerdium reset-config` restores the Nerdium shell
and default settings.

Nerdium also runs **Quickshell shells**: copy one into the config home. What maps to Windows and
what cannot: [docs/shells.md](docs/shells.md). Ready-made ports:
[waku-ports](https://github.com/JanDeDobbeleer/waku-ports). Key bindings (`keys.conf`):
[the wakukeys guide](https://github.com/JanDeDobbeleer/waku/wiki/wakukeys).

## Commands

| Command | What it does |
| --- | --- |
| `nerdium start` / `stop` / `restart` | start or stop the shell (stopping brings the taskbar back) |
| `nerdium reload` | reload `shell.qml` and `theme.qml` |
| `nerdium menu` / `themes` / `backgrounds` / `monitor` | open the Nerdium menu, the theme or background picker, the monitor |
| `nerdium background next` / `previous` / `screen <n>` / `show` | the background rotation now (the menu sets it up) |
| `nerdium background folder <path>` / `pick` / `theme` | rotate pictures from a folder of your own, or the theme's |
| `nerdium theme wallpaper add` / `folder` | add your own backgrounds to the active theme |
| `nerdium theme font "<family>"` / `default` | the bar's font |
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
| `nerdium update` | install the latest release if it is newer (`update force` reinstalls it) |
| `nerdium uninstall` | remove Nerdium (`-RemoveConfig` also deletes your config) |

The engine's own commands work too, through `nerdiumctl` (`nerdiumctl tile ...`,
`nerdiumctl desktop ...`, `nerdiumctl wallpaper ...`); the engine docs call it `wakuc`:
[src/app/README.md](src/app/README.md).

## Update and uninstall

```powershell
nerdium update
nerdium uninstall
```

Nerdium also updates itself: each time it starts (at sign-in, say), and when the PC wakes from
sleep, it checks for a newer release and, if there is one, installs it and comes back on it. Turn
those off in the menu (Update > Update When Nerdium Starts, Update After Sleep) or with
`"update": { "onStart": false, "onWake": false }` in `nerdium.json`; what it did is in
`%LOCALAPPDATA%\Nerdium\update.log` (and on the last line of `nerdium doctor`).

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
| The bar vanished | Nerdium starts it again by itself; after three crashes in two minutes it gives the Windows taskbar back. `%LOCALAPPDATA%\waku\supervisor.log` lists every exit; `nerdium start` brings it back |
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

In the source the engine keeps waku's names (`waku.exe`, `wakuc.exe`, `wakukeys.exe`,
`import waku`), so upstream waku changes merge cleanly every day. The package ships the programs as
`nerdium.exe`, `nerdiumctl.exe` and `nerdium-keys.exe`, and Task Manager lists them as Nerdium;
`nerdium` is the front door.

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
- **The NerdiumShell logo** (the Prismatic Cut mark, wordmarks and the one-glyph logo font in
  [assets/brand](assets/brand)) is the project's own artwork.
- **JetBrainsMono Nerd Font** (SIL OFL 1.1) is downloaded by the installer from the Nerd Fonts
  release, not redistributed here.
