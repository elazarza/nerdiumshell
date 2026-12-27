# Installing Nerdium

## Requirements

- Windows 10 22H2 or Windows 11, x64 (ARM64 builds are possible from source; releases are x64).
- PowerShell 5.1 (built into Windows) or 7.
- No admin rights, except once for the Microsoft Visual C++ runtime if it is missing (the installer
  runs Microsoft's `vc_redist.x64.exe` and Windows asks for permission).

## Ways to install

| Way | Command |
| --- | --- |
| Latest release, one line | `irm https://raw.githubusercontent.com/elazarza/nerdiumshell/main/install.ps1 \| iex` |
| A downloaded release zip | unzip, then `powershell -ExecutionPolicy Bypass -File .\install.ps1` |
| A zip or folder elsewhere | `.\install.ps1 -Package C:\path\nerdium-0.1.0-x64.zip` |
| A specific release | `.\install.ps1 -Version v0.1.0` |
| From source | build, package, install: [development.md](development.md#package-and-install-your-build) |

`irm | iex` runs the installer with its defaults. To pass options, download it first:

```powershell
irm https://raw.githubusercontent.com/elazarza/nerdiumshell/main/install.ps1 -OutFile install.ps1
powershell -ExecutionPolicy Bypass -File .\install.ps1 -Theme matrix -NoAutostart
```

## Options

| Option | Default | Effect |
| --- | --- | --- |
| `-Theme <name>` | `abstract-black` | first theme, from `nerdium theme catalog` (only when no theme is active yet) |
| `-NoAutostart` | off | do not start Nerdium at sign-in |
| `-NoFonts` | off | do not install JetBrainsMono Nerd Font (some icons will show as boxes) |
| `-NoStart` | off | do not start Nerdium when the install finishes |
| `-NoCount` | off | do not add this install to the count; `$env:NERDIUM_NO_COUNT=1` does the same for the one-line install |
| `-Package <zip or folder>` | none | install from this package instead of downloading |
| `-Version <tag>` | `latest` | which release to download |
| `-Update` | off | used by `nerdium update`: download even when run from a package, keep the autostart choice |

## What it changes

| Where | What |
| --- | --- |
| `%LOCALAPPDATA%\Programs\Nerdium` | the program: engine, `bin\`, `themes\`, `examples\` |
| `%USERPROFILE%\.config\nerdium` | your config: `shell.qml`, `theme.qml`, `widgets\`, `themes\` |
| User PATH | `...\Programs\Nerdium` and `...\Programs\Nerdium\bin` first |
| User variables | `NERDIUM_HOME`, `WAKU_CONFIG_HOME` |
| Start menu | `Nerdium` |
| Startup folder | `Nerdium` (unless `-NoAutostart`) |
| Fonts (per user) | JetBrainsMono Nerd Font Regular and Bold, normal and proportional |
| Desktop | the active theme's wallpaper |

An existing waku config in `%USERPROFILE%\.config\waku` is copied into the Nerdium config home on
the first install, so a waku user keeps their bar.

## Checks

The release zip's SHA-256 is compared with the digest GitHub records for the release asset. The
font is downloaded from a pinned Nerd Fonts release and checked against a fixed SHA-256.

## Install count

After a first install of a release, the installer posts one word, `site` or `github` (where the
script came from), to `https://nerdium.ipw.nz/api/v1/installs`, which keeps a total per day and
nothing else. Updates and development builds are not counted, and a failed post is ignored.

## Verify

```powershell
nerdium doctor
```

Every line should say `ok`. `nerdium status` should end in `error=none`.

## Uninstall

```powershell
nerdium uninstall                 # keeps your config
nerdium uninstall -RemoveConfig   # deletes it too
```

The font and the wallpaper are left as they are. Windows, Windows Terminal and VS Code get back the
colours they had before.
