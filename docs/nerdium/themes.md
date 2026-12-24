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
