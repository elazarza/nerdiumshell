# Themes

Nerdium reads [Omarchy](https://omarchy.org/) themes and turns the active one into the engine's
`theme.qml`. The tool behind `nerdium theme` is [`tools/theme/waku-theme.ps1`](../../tools/theme/waku-theme.ps1);
its reference is [tools/theme/README.md](../../tools/theme/README.md).

## Using themes

```powershell
nerdium theme catalog                 # the library: * active, + installed
nerdium theme install outpost         # install from the library and switch to it
nerdium theme marketplace             # every theme of themes.omarchy.org
nerdium theme install snow            # a name the library does not have: from that catalogue
nerdium theme install https://github.com/owner/omarchy-x-theme   # any Omarchy theme repository
nerdium theme install C:\themes\mine  # a folder
nerdium theme set matrix              # switch between installed themes
nerdium theme wallpaper next          # cycle the theme's wallpapers
nerdium theme list | current | update | remove <name>
```

Installed themes live in `%USERPROFILE%\.config\nerdium\themes\<name>`; the active one is named in
`themes\.current`.

## What a theme sets

| From the theme | In Nerdium |
| --- | --- |
| `colors.toml` (`foreground`, `background`, `accent`, `red`, `green`, `yellow`, ...) | text, accent, warning colours, widget fills |
| `alacritty.toml` (Omarchy 3 themes) | the same, from the terminal palette |
| `shell.bar.toml` | bar background and transparency, text colour, pill height |
| `shell.popups.toml`, `shell.menu.toml` | popup background and border, selection colour |
| `backgrounds\` | the wallpaper (first by name) |
| `backgrounds\animated\` | animated backgrounds (GIFs, videos), each with a still of the same name as its poster: in the Background picker and the rotation's animated mode. Omarchy ignores the folder |
| `waku\theme.qml` | used as is, if the theme ships one |
| `nerdium\material.json` | the bar and the floating dock drawn as cut glass ([Aurum Prism](../../themes/nerdium/aurum-prism)) or aurora ice ([Aurora Veil](../../themes/nerdium/aurora-veil)). The Dynamic Glass dock needs no file: it takes `background`, `accent` and a second palette colour from `colors.toml` |

Not carried over: Hyprland's blur, rounding and animations on application windows, and terminal
configs. Nerdium styles its own bars and popups.

## Your tweaks

`%USERPROFILE%\.config\nerdium\theme.overrides.toml` holds `ThemeSpec` keys applied on top of every
theme (`fontFamily`, `fontSize`, `radius`, `pillHeight`, `accent`, ...).

## The library and its licences

Themes made for Nerdium live in `themes\nerdium\` and ship whole (Aurum Prism, Aurora Veil). The community
themes come in three tiers, decided per theme from its licence files: **bundled** (everything ships), **config +
fetch** (configuration ships, wallpapers are downloaded from the author) and **from author**
(nothing ships; the theme is downloaded from the author). The policy, the allowed licences and how
to add a theme: [themes/README.md](../../themes/README.md).

## Making a theme for Nerdium

Make an Omarchy theme ([Omarchy's guide](https://omarchy.org/manual/making-your-own-theme/)):
`colors.toml` is enough; add `shell.bar.toml` for the bar and `backgrounds\` for wallpapers. Put a
`LICENSE` in the repository, and say where every wallpaper comes from (your own, or a named licence)
so it can be bundled.

## The theme in Windows and other programs

A theme also colours what is around the bar. Appearance > App Windows (`apps.*` in `nerdium.json`)
has a switch for each:

| Switch | What it changes |
| --- | --- |
| `windows` | Windows' dark or light mode and its accent colour, so Settings, File Explorer, Notepad and other apps that follow them match |
| `frames` | the border of every window (the accent on the one in front) and the title bar of programs that use Windows' own. Windows 11 only, while Nerdium runs |
| `terminal` | Windows Terminal: a "Nerdium" colour scheme for every profile that does not name its own, and a matching tab bar |
| `vscode` | VS Code, Insiders and VSCodium: the interface and the main syntax colours, over the VS Code theme you use. **Off by default** |

What was there before is saved first, and switching off (or uninstalling Nerdium) puts it back. A
colour you have changed by hand since then is yours and stays; in VS Code, colours you have set
yourself always win. Comments and layout of the settings files are kept.

Programs that draw their own title bar (browsers, Discord, Spotify) show only the border, and windows
of programs running as administrator keep Windows' colours.

`nerdium theme apps` shows what is themed, `nerdium theme apps sync` applies the switches and
`nerdium theme apps restore` puts everything back. The code is
[`tools/theme/app-themes.ps1`](../../tools/theme/app-themes.ps1); `tools/theme/test-app-themes.ps1`
tests it without touching your settings.
