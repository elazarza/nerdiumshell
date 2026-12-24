# waku-theme: Omarchy themes for waku

`waku-theme` installs [Omarchy](https://omarchy.org/) themes and turns the active one into waku's
`theme.qml`, then sets the theme's wallpaper and reloads the bar. Your `shell.qml` (which bars, which
widgets, which edge) is never touched: a theme changes the look, not the layout.

```powershell
tools\theme\install.ps1                      # puts waku-theme on your PATH and installs the font (per user)

waku-theme install https://github.com/devSviat/omarchy-abstract-black-theme
waku-theme install owner/omarchy-some-theme -NoSet   # download only
waku-theme marketplace                       # every theme of themes.omarchy.org
waku-theme install omarchy:snow -NoSet       # one of them, at the version Omarchy checked
waku-theme set abstract-black                # switch
waku-theme list                              # * marks the active theme
waku-theme wallpaper next                    # cycle the theme's backgrounds (also: previous, list)
waku-theme update                            # git pull, or Omarchy's latest checked version; re-applies the active one
waku-theme remove some-theme
waku-theme fonts                             # install JetBrainsMono Nerd Font (install.ps1 does this)
```

## The font

Omarchy's font is JetBrainsMono Nerd Font, and waku needs it too: the `Wifi` widget draws its
Wi-Fi, Ethernet and VPN icons in its proportional variant (`Theme.iconFontFallback`,
`JetBrainsMono NFP`). Without it that widget shows an empty box.

`install.ps1` installs it unless you pass `-NoFonts`; `waku-theme fonts` does it on its own. It
downloads `JetBrainsMono.tar.xz` from the pinned Nerd Fonts release (v3.5.1, 7 MB, SHA-256
checked), installs only the Regular and Bold files of `JetBrainsMono NF` and `JetBrainsMono NFP` to
`%LOCALAPPDATA%\Microsoft\Windows\Fonts` for the current user (no admin), and re-applies the active
theme so it uses them. **Restart waku afterwards** (`wakuc quit`, then start it): it reads the font
list once, at start.

Themes live in `<config home>\themes\<name>`; the config home is the one waku uses
(`WAKU_CONFIG_HOME`, else `%USERPROFILE%\.config\waku`).

## What it reads

| Omarchy file | Becomes |
| --- | --- |
| `colors.toml` (Omarchy 4) | `text`, `accent`, `warn` / `good` / `caution`, the widget fills, `onAccent` |
| `alacritty.toml` (Omarchy 3 themes without `colors.toml`) | the same, from the terminal palette |
| `shell.bar.toml` | `surface` (`background` at `background-alpha`), bar `text`, `pillHeight` |
| `shell.popups.toml` | `popupSurface`, `popupBorder` (`hyprland.active-border` references resolve to `colors.toml`) |
| `shell.menu.toml` | `fillActive` from `selected-background` |
| `backgrounds\` | the wallpaper (first file by name; `waku-theme wallpaper next` cycles) |
| `waku\theme.qml` | used as is: a theme can ship its own waku look |

Omarchy bars are flat, so the generated theme sets `barFill` transparent and lights a widget on hover.
The font is JetBrainsMono Nerd Font when installed (see [The font](#the-font)), else Cascadia Mono.

What does not carry over: Hyprland's blur, rounding, borders and animations on application windows
(`hyprland.lua`), and terminal configs. waku styles its own bars and popups only.

## Your tweaks

`<config home>\theme.overrides.toml` holds `ThemeSpec` keys applied on top of every theme:

```toml
fontFamily = "Cascadia Code"
fontSize = 14
radius = -1
```

## A bar to go with it

[`examples/nerdium`](../../examples/nerdium) is a bottom bar that stands in for the Windows taskbar:
a Start button, virtual desktops and app icons on the left, the clock in the middle, the tray, media,
Wi-Fi, Bluetooth, volume, battery, CPU, memory, notifications and the control center on the right
(the Wi-Fi icon needs [the font](#the-font)). It sets
`exclusive: true`, so maximised windows stop above it. Copy its files into your config home.
