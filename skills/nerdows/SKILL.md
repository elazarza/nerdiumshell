---
name: nerdows
description: Install, check, theme and configure Nerdows, the Windows desktop shell that replaces the taskbar and runs Omarchy themes. Use when the user wants Nerdows installed or removed, wants to switch or add an Omarchy theme on Windows, wants to change their Nerdows bar (widgets, position, size), or reports a Nerdows problem (missing icons, bar errors, taskbar or wallpaper issues).
---

# Nerdows

Nerdows is a QML desktop shell for Windows (engine: waku). `nerdows` is its command; the full guide
for agents is `docs/agents/README.md` in https://github.com/elazarza/nerdows. Read it before
acting; this skill is the short form.

## Rules

1. **Ask first.** Installing hides the Windows taskbar, sets the wallpaper, installs a font, changes
   the user PATH and (unless `-NoAutostart`) starts at sign-in. Get the user's yes, and ask about
   autostart separately.
2. **No elevation.** Only Microsoft's Visual C++ runtime may need it; Windows shows a UAC prompt
   that only the user can approve. Never try to approve or bypass it.
3. **Verify, then report.** Use `nerdows doctor` and `nerdows status` (`error=none`). Say what you
   checked and what you could not (for example "not checked visually").
4. **Generated files.** Never edit `theme.qml`; use `theme.overrides.toml` and `nerdows theme apply`.
5. **Licences.** Do not bundle theme wallpapers whose licence is not proven (`themes/README.md`);
   do not copy Quickshell source code (`docs/nerdows/upstream.md`).

## Install

```powershell
irm https://raw.githubusercontent.com/elazarza/nerdows/main/install.ps1 -OutFile $env:TEMP\nerdows-install.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\nerdows-install.ps1 -NoAutostart
& "$env:LOCALAPPDATA\Programs\Nerdows\bin\nerdows.cmd" doctor
```

Options: `-Theme <name>`, `-NoAutostart`, `-NoFonts`, `-NoStart`, `-Package <zip|folder>`, `-Version <tag>`.
Until the user opens a new shell, call `nerdows.cmd` by its full path as above.

## Operate

| Goal | Command | Check |
| --- | --- | --- |
| Themes available | `nerdows theme catalog` | list prints; `*` marks the active theme |
| Switch theme | `nerdows theme install <name>` or `nerdows theme set <name>` | `nerdows theme current` |
| Outside theme | `nerdows theme install https://github.com/<owner>/<repo>` | it needs `colors.toml` or `alacritty.toml` |
| Wallpaper | `nerdows theme wallpaper next` | prints the file name |
| Icons are boxes | `nerdows theme fonts`, then `nerdows restart` | `nerdows doctor` font line ok |
| Edit the bar | edit `%USERPROFILE%\.config\nerdows\shell.qml` | `nerdows status` ends in `error=none` |
| Default bar back | `nerdows reset-config` | `nerdows status` |
| Taskbar back | `nerdows stop` | the Windows taskbar shows |
| Autostart | `nerdows autostart on` / `off` (with consent) | `nerdows doctor` info line |
| Update | `nerdows update` | `nerdows version` |
| Remove | `nerdows uninstall` (`-RemoveConfig` deletes the config) | install folder gone |

Bar basics: the `Panel` that replaces the taskbar keeps `exclusive: true`; `edge` is
`Panel.Top | Bottom | Left | Right`; widgets go in `start`, `center` and `end` of `PanelLayout`.
Widget files with usage comments: `%LOCALAPPDATA%\Programs\Nerdows\modules\waku\widgets\*.qml`.

To port a Quickshell shell or recreate a screenshot, use the `waku-shell` skill.
