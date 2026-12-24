# Nerdium for AI agents

How an AI agent installs, checks, configures and extends Nerdium on a user's Windows PC. Every step
has a command whose output tells you whether it worked. Report what you verified and what you did
not; never claim a step you could not check.

## What Nerdium is

A desktop shell for Windows: a QML bar that replaces the Windows taskbar and runs Omarchy themes.
The engine is waku (`waku.exe` runs the bar, `wakuc.exe` controls it); `nerdium` is the front door
(`bin\nerdium.ps1`). Quickshell shells run on it through its Quickshell-compatible modules.

## Ground rules

- **Ask before installing.** Installing changes the user's desktop: it hides the Windows taskbar,
  sets a wallpaper, adds a sign-in item, installs a font and changes the user PATH. Say so and get a
  yes. Pass `-NoAutostart` if the user has not agreed to start at sign-in.
- **No admin.** Everything is per user. The only elevation is Microsoft's Visual C++ runtime when it
  is missing: Windows shows a UAC prompt that **only the user** can approve. Tell them to expect it.
  Never try to approve, bypass or script around a UAC prompt.
- **Pick a shell deliberately.** Commands below are PowerShell. From a POSIX shell (Git Bash), call
  `powershell -NoProfile -Command "..."`.
- **PATH changes need a new process.** After installing, call
  `%LOCALAPPDATA%\Programs\Nerdium\bin\nerdium.cmd` by full path, or start a new shell.
- **The user's wallpaper may be managed.** On work machines a policy can reset it. Report it; do not
  fight it.
- **Licences.** Do not add a theme's wallpapers to `themes\bundled` unless their licence allows it
  (`themes\README.md`). Do not copy Quickshell source code into this repository
  (`docs\nerdium\upstream.md`).

## Install

```powershell
irm https://raw.githubusercontent.com/elazarza/nerdiumshell/main/install.ps1 -OutFile $env:TEMP\nerdium-install.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File $env:TEMP\nerdium-install.ps1 -NoAutostart
```

Options: `-Theme <name>`, `-NoAutostart`, `-NoFonts`, `-NoStart`, `-Package <zip|folder>`,
`-Version <tag>`. The installer prints `==>` lines per step and ends with
`Nerdium <version> is installed.`; any failure throws with the reason.

## Verify

```powershell
& "$env:LOCALAPPDATA\Programs\Nerdium\bin\nerdium.cmd" doctor
```

| Line | Meaning if FAIL | Fix |
| --- | --- | --- |
| engine installed | `waku.exe` missing | reinstall |
| theme library | `themes\sources.json` missing | reinstall |
| config home has shell.qml | no bar config | `nerdium reset-config` |
| a theme is active | no `themes\.current` | `nerdium theme install abstract-black` |
| JetBrainsMono Nerd Font | icons render as boxes | `nerdium theme fonts`, then `nerdium restart` |
| WAKU_CONFIG_HOME | engine reads another config | reinstall |
| running: ... error=none | the QML failed to load | read the error in `nerdium status`, fix `shell.qml` |

`doctor` exits 1 when any line fails. `wakuc status` prints
`running; pid=...; windows=N; safe=no; error=none` when the bar is healthy.

To check what is on screen, take a screenshot of the bar's edge (default: the bottom 48 px) and look
at it; `[System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea` shows the reserved strip (the
height shrinks by the bar's thickness when `exclusive: true`).

## Files

| Path | Owner | Notes |
| --- | --- | --- |
| `%LOCALAPPDATA%\Programs\Nerdium` (`$env:NERDIUM_HOME`) | installer | replaced on update; do not edit |
| `%USERPROFILE%\.config\nerdium` (`$env:WAKU_CONFIG_HOME`) | user | config home |
| `...\nerdium.json` | user, the Nerdium menu | **the settings**: bar position/style/size/indicators/clock, dock (merged or separate, edge, icon size, grouping by app or program, window picker), keyboard-language indicator, icon pack, background rotation, menu hotkey. Saving applies it live. Reference: `docs\nerdium\menu.md` |
| `...\shell.qml` | user | loads the Nerdium shell (`Nerdium.Shell {}`); replace it only to build a bar from scratch |
| `...\nerdium\` | installer | the Nerdium shell (bar, dock, menu, pickers, monitor); **replaced on update, do not edit** |
| `...\backgrounds\<theme>\` | user | backgrounds the user added to a theme (kept across theme updates) |
| `...\theme.qml` | `nerdium theme` | **generated**; edits are overwritten on the next `theme set` |
| `...\theme.overrides.toml` | user | ThemeSpec keys applied on top of every theme |
| `...\widgets\*.qml` | user | custom widgets, used as `TypeName {}` after `import "widgets"` |
| `...\themes\<name>\` | `nerdium theme` | installed themes; `.current` names the active one |
| `...\keys.conf` | user | global hotkeys (whkd syntax), read by `wakukeys` |

## Common tasks

**Switch theme.** `nerdium theme catalog` lists names; `nerdium theme install <name>` installs and
switches (`-NoSet` only installs); `nerdium theme set <name>` switches. It rewrites `theme.qml`,
sets the wallpaper and reloads the bar. Verify: `nerdium theme current`.

**Install an outside theme.** `nerdium theme marketplace` lists Omarchy's catalogue (`-Json` for
everything it knows); `nerdium theme install omarchy:<name>` installs from it. Any repository: `nerdium theme install https://github.com/<owner>/<repo>`. It must
have `colors.toml` (Omarchy 4) or `alacritty.toml` (Omarchy 3), else it is refused.

**Change the bar or dock.** Edit `nerdium.json` (read it first; keep it valid JSON; change only
the keys asked for). Examples: bar on top `{"bar":{"edge":"top"}}`; a separate dock at the bottom
`{"dock":{"merged":false,"edge":"bottom"}}`; a floating macOS-style dock with the bar on top
`{"bar":{"edge":"top"},"dock":{"merged":false,"style":"floating"}}` (auto-hide only while a window is maximised:
`{"dock":{"floating":{"autoHide":"maximized"}}}`, or `"always"`; Dynamic Glass in the theme's colours: `{"dock":{"floating":{"glass":true}}}`); hide the CPU `{"bar":{"indicators":{"cpu":false}}}`;
12-hour clock `{"bar":{"clockFormat":"ddd d MMM   h:mm AP"}}`; Nerd icons `{"icons":"nerd"}`;
rotate backgrounds every hour on each screen `{"rotation":{"enabled":true,"minutes":60,"perMonitor":true}}`.
The bar follows on save. Then `nerdium status` must end in `error=none`. All keys:
`docs\nerdium\menu.md`.

**Open the menu, pickers or monitor for the user.** `nerdium menu`, `nerdium themes`,
`nerdium backgrounds`, `nerdium monitor`.

**Build a bar from scratch** (only when asked): replace `shell.qml` with a waku shell. Keep
`exclusive: true` on the panel that replaces the taskbar. On an error the previous bar stays and
`nerdium status` names the file and line. Widgets: the QML files in
`%LOCALAPPDATA%\Programs\Nerdium\modules\waku\widgets` and `docs\wiki\QML-reference.md`.

**Tweak a theme.** Put keys in `theme.overrides.toml`, then `nerdium theme apply`. Do not edit
`theme.qml`.

**Port a Quickshell shell or recreate a screenshot.** Use the `waku-shell` skill
(`skills\waku-shell\SKILL.md`): it works from a measured spec, keeps only elements with a Windows
backend and reports what it dropped. What maps to Windows: `docs\shells.md`.

**Start at sign-in.** Only with the user's agreement: `nerdium autostart on` (`off` to undo).

**Get the taskbar back.** `nerdium stop` (it returns when the shell exits), or `nerdium taskbar show`
while it runs.

## What an agent cannot do

- Approve UAC prompts (the Visual C++ runtime, if missing).
- See the bar without a screenshot tool; say "not checked visually" when you have none.
- Override a wallpaper set by group policy.
- Make Linux-only Quickshell features work: Hyprland/i3 IPC, greetd, PAM, polkit and session-lock
  surfaces load as inert or hand off to Windows (`docs\shells.md`).

## Uninstall

```powershell
& "$env:LOCALAPPDATA\Programs\Nerdium\bin\nerdium.cmd" uninstall
```

Keeps the config unless `-RemoveConfig`. Verify: `Test-Path $env:LOCALAPPDATA\Programs\Nerdium` is
`False` and the Windows taskbar is visible.
