---
name: nerdium
description: Install, check, theme and configure Nerdium, the Windows desktop shell that replaces the taskbar and runs Omarchy themes. Use when the user wants Nerdium installed or removed, wants to switch or add an Omarchy theme on Windows, wants to change their Nerdium bar (widgets, position, size), or reports a Nerdium problem (missing icons, bar errors, taskbar or wallpaper issues).
---

# Nerdium

Nerdium is a QML desktop shell for Windows (engine: waku). `nerdium` is its command; the full guide
for agents is `docs/agents/README.md` in https://github.com/elazarza/nerdiumshell. Read it before
acting; this skill is the short form.

## Rules

1. **Ask first.** Installing hides the Windows taskbar, sets the wallpaper, installs a font, changes
   the user PATH and (unless `-NoAutostart`) starts at sign-in. Get the user's yes, and ask about
   autostart separately.
2. **No elevation.** Only Microsoft's Visual C++ runtime may need it; Windows shows a UAC prompt
   that only the user can approve. Never try to approve or bypass it.
3. **Verify, then report.** Use `nerdium doctor` and `nerdium status` (`error=none`). Say what you
   checked and what you could not (for example "not checked visually").
4. **Generated files.** Never edit `theme.qml`; use `theme.overrides.toml` and `nerdium theme apply`.
5. **Licences.** Do not bundle theme wallpapers whose licence is not proven (`themes/README.md`);
   do not copy Quickshell source code (`docs/nerdium/upstream.md`).

## Install

```powershell
irm https://raw.githubusercontent.com/elazarza/nerdiumshell/main/install.ps1 -OutFile $env:TEMP\nerdium-install.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\nerdium-install.ps1 -NoAutostart
& "$env:LOCALAPPDATA\Programs\Nerdium\bin\nerdium.cmd" doctor
```

Options: `-Theme <name>`, `-NoAutostart`, `-NoFonts`, `-NoStart`, `-Package <zip|folder>`, `-Version <tag>`.
Until the user opens a new shell, call `nerdium.cmd` by its full path as above.

## Operate

| Goal | Command | Check |
| --- | --- | --- |
| Themes available | `nerdium theme catalog` | list prints; `*` marks the active theme |
| Switch theme | `nerdium theme install <name>` or `nerdium theme set <name>` | `nerdium theme current` |
| Outside theme | `nerdium theme install https://github.com/<owner>/<repo>` | it needs `colors.toml` or `alacritty.toml` |
| Wallpaper | `nerdium theme wallpaper next` | prints the file name |
| Icons are boxes | `nerdium theme fonts`, then `nerdium restart` | `nerdium doctor` font line ok |
| Bar, dock, icons, rotation | edit `%USERPROFILE%\.config\nerdium\nerdium.json` (keys: `docs/nerdium/menu.md`) | `nerdium status` ends in `error=none` |
| Show the user a picker | `nerdium menu`, `nerdium themes`, `nerdium backgrounds`, `nerdium monitor` | it opens on screen |
| Add backgrounds | `nerdium theme wallpaper add <files>` | `nerdium theme wallpaper list` |
| Default bar back | `nerdium reset-config` | `nerdium status` |
| Taskbar back | `nerdium stop` | the Windows taskbar shows |
| Autostart | `nerdium autostart on` / `off` (with consent) | `nerdium doctor` info line |
| Update | `nerdium update` (only if newer; `force` reinstalls). Nerdium also updates itself on start (`update.onStart`) | `nerdium version`; `%LOCALAPPDATA%\Nerdium\update.log` |
| Remove | `nerdium uninstall` (`-RemoveConfig` deletes the config) | install folder gone |

`nerdium.json` examples: `{"bar":{"edge":"top"}}`, `{"dock":{"merged":false,"edge":"bottom"}}`,
`{"bar":{"indicators":{"cpu":false}}}`, `{"icons":"nerd"}`, `{"dock":{"groupBy":"process"}}`,
`{"dock":{"windowPicker":false}}`, `{"bar":{"indicators":{"language":false}}}`,
`{"bar":{"edge":"top"},"dock":{"merged":false,"style":"floating"}}` (macOS-style floating dock),
`{"rotation":{"enabled":true,"minutes":60,"perMonitor":true}}`. Never edit the `nerdium` folder in
the config home (replaced on update) or `theme.qml` (generated).

To port a Quickshell shell or recreate a screenshot, use the `waku-shell` skill.
