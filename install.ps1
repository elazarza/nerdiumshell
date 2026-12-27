<#
.SYNOPSIS
    Install or update Nerdium, the Windows desktop shell that runs Omarchy themes.

.DESCRIPTION
    Per user, no admin (except the one-time Microsoft Visual C++ runtime, if it is missing).

    1. Gets the package: -Package <folder or zip>, else this script's own folder when it sits in a
       package, else the latest (or -Version) release from github.com/elazarza/nerdiumshell, checked
       against the SHA-256 GitHub records for the asset.
    2. Installs it to %LOCALAPPDATA%\Programs\Nerdium, puts its bin\ and then it first on your PATH, and
       sets NERDIUM_HOME and WAKU_CONFIG_HOME (%USERPROFILE%\.config\nerdium) for your account.
    3. Writes the default bottom bar to the config home if it has none (an existing waku config
       in %USERPROFILE%\.config\waku is copied over instead).
    4. Installs JetBrainsMono Nerd Font (-NoFonts skips it) and the -Theme (default: abstract-black).
    5. Adds Nerdium to the Start menu, starts it at sign-in (-NoAutostart skips it) and starts it
       now (-NoStart skips it).
    6. After a first install, adds one to the install count at nerdium.ipw.nz: the word site or
       github, for where this script came from, and nothing else. Updates are not counted.
       -NoCount or NERDIUM_NO_COUNT=1 skips it.

    One line, from PowerShell:
        irm https://raw.githubusercontent.com/elazarza/nerdiumshell/main/install.ps1 | iex

.EXAMPLE
    .\install.ps1
    .\install.ps1 -Theme matrix -NoAutostart
    .\install.ps1 -Package .\nerdium-0.1.0-x64.zip
    .\install.ps1 -Update
#>
param(
    [string]$Version = 'latest',
    [string]$Package,
    [string]$Theme = 'abstract-black',
    [switch]$NoAutostart,
    [switch]$NoFonts,
    [switch]$NoStart,
    [switch]$NoCount,
    [switch]$Update
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$Repo = 'elazarza/nerdiumshell'
# nerdium.ipw.nz/install.ps1 serves this script with 'site' here; keep the line as it is.
$InstallSource = 'github'
$CountUrl = 'https://nerdium.ipw.nz/api/v1/installs'
$Dest = Join-Path $env:LOCALAPPDATA 'Programs\Nerdium'
$ConfigHome = Join-Path $env:USERPROFILE '.config\nerdium'
$OldConfig = Join-Path $env:USERPROFILE '.config\waku'
$tar = Join-Path $env:SystemRoot 'System32\tar.exe'
$work = Join-Path ([IO.Path]::GetTempPath()) ("nerdium-install-" + [Guid]::NewGuid().ToString('N'))

function Step([string]$Text) { Write-Host "==> $Text" -ForegroundColor Cyan }

# The bar's program in a package or install folder: nerdium.exe since 0.4.10, waku.exe before.
function Get-BarExe([string]$Dir) {
    foreach ($name in 'nerdium.exe', 'waku.exe') {
        $p = Join-Path $Dir $name
        if (Test-Path -LiteralPath $p) { return $p }
    }
    return $null
}

function Expand-Package([string]$ZipPath) {
    $into = Join-Path $work 'pkg'
    New-Item -ItemType Directory -Force $into | Out-Null
    & $tar -xf $ZipPath -C $into
    if ($LASTEXITCODE -ne 0) { throw "Could not unpack $ZipPath" }
    # -Filter, one name at a time: Windows PowerShell ignores -Include next to -LiteralPath and
    # would return the first folder.
    $exe = @(Get-ChildItem -LiteralPath $into -Recurse -Filter nerdium.exe) +
           @(Get-ChildItem -LiteralPath $into -Recurse -Filter waku.exe) | Select-Object -First 1
    if (-not $exe) { throw "$ZipPath is not a Nerdium package (no nerdium.exe)." }
    return $exe.DirectoryName
}

function Get-ReleasePackage {
    $api = if ($Version -eq 'latest') { "https://api.github.com/repos/$Repo/releases/latest" } else { "https://api.github.com/repos/$Repo/releases/tags/$Version" }
    Step "Looking up the $Version release of $Repo"
    $release = Invoke-RestMethod -UseBasicParsing -Uri $api -Headers @{ 'User-Agent' = 'nerdium-installer' }
    $asset = $release.assets | Where-Object { $_.name -like 'nerdium-*-x64.zip' } | Select-Object -First 1
    if (-not $asset) { throw "Release $($release.tag_name) has no nerdium-*-x64.zip asset." }
    $zip = Join-Path $work $asset.name
    Step "Downloading $($asset.name) ($([math]::Round($asset.size / 1MB)) MB)"
    Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile $zip
    if ($asset.PSObject.Properties.Name -contains 'digest' -and $asset.digest -match '^sha256:([0-9a-f]{64})$') {
        $want = $Matches[1]
        $got = (Get-FileHash -Algorithm SHA256 $zip).Hash.ToLowerInvariant()
        if ($got -ne $want) { throw "Checksum mismatch for $($asset.name): expected $want, got $got" }
        Write-Host "    SHA-256 verified"
    }
    return Expand-Package $zip
}

# A first install of a release (not an update, not a 'dev' build), unless the user said no.
function Test-CountInstall([string]$InstallVersion) {
    return (-not $Update -and -not $NoCount -and -not $env:NERDIUM_NO_COUNT -and
        $InstallVersion -match '^\d+\.\d+\.\d+$' -and -not (Get-BarExe $Dest) -and
        -not (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'Programs\Nerdows')))
}

# Never fails or holds up an install.
function Send-InstallCount {
    try {
        Invoke-WebRequest -UseBasicParsing -Method Post -Uri $CountUrl -ContentType 'text/plain' -Body $InstallSource -TimeoutSec 5 | Out-Null
    } catch { }
}

function Test-VcRuntime {
    $key = 'HKLM:\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\X64'
    $v = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue
    return ($v -and $v.Installed -eq 1 -and $v.Major -ge 14 -and $v.Minor -ge 40)
}

function Set-UserPathFirst([string[]]$Dirs) {
    $current = [Environment]::GetEnvironmentVariable('Path', 'User')
    $parts = @($current -split ';' | Where-Object { $_ -and ($Dirs -notcontains $_) })
    [Environment]::SetEnvironmentVariable('Path', (@($Dirs) + $parts) -join ';', 'User')
    $env:Path = (@($Dirs) + @($env:Path -split ';' | Where-Object { $_ -and ($Dirs -notcontains $_) })) -join ';'
}

function New-Shortcut([string]$Path, [string]$Target, [string]$Arguments = '') {
    $shell = New-Object -ComObject WScript.Shell
    $s = $shell.CreateShortcut($Path)
    $s.TargetPath = $Target
    $s.Arguments = $Arguments
    $s.WorkingDirectory = $Dest
    $s.Description = 'Nerdium desktop shell'
    $s.Save()
}

New-Item -ItemType Directory -Force $work | Out-Null
try {
    # 1. The package.
    $source = $null
    if ($Package) {
        $source = if ((Get-Item $Package).PSIsContainer) { (Resolve-Path $Package).Path } else { Expand-Package (Resolve-Path $Package).Path }
    } elseif (-not $Update -and $PSScriptRoot -and (Get-BarExe $PSScriptRoot)) {
        $source = $PSScriptRoot
    } else {
        $source = Get-ReleasePackage
    }
    if (-not (Get-BarExe $source)) { throw "No nerdium.exe in $source" }
    $version = if (Test-Path (Join-Path $source 'VERSION')) { ([IO.File]::ReadAllText((Join-Path $source 'VERSION'))).Trim() } else { 'dev' }

    # An update that downloaded a release hands over to that release's own installer, so what a
    # release changes in installing applies to the update that brings it (not to the one after).
    $packaged = Join-Path $source 'install.ps1'
    if ($Update -and -not $Package -and (Test-Path $packaged)) {
        $pass = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $packaged, '-Update', '-Package', $source, '-Theme', $Theme)
        if ($NoAutostart) { $pass += '-NoAutostart' }
        if ($NoFonts) { $pass += '-NoFonts' }
        if ($NoStart) { $pass += '-NoStart' }
        & powershell.exe @pass
        if ($LASTEXITCODE -ne 0) { throw "The Nerdium $version installer failed ($LASTEXITCODE)." }
        return
    }

    $count = Test-CountInstall $version
    if ($count) { Write-Host '    Adds one to the anonymous install count when done ($env:NERDIUM_NO_COUNT=1 skips it)' }

    # 2. Stop a running shell (Nerdium or any waku), so its files can be replaced.
    $running = @(Get-Process nerdium, waku -ErrorAction SilentlyContinue)
    if ($running) {
        Step 'Stopping the running shell'
        # The control client reports to stderr when it finds no bar for a config home; that is not a failure.
        $saved = $ErrorActionPreference
        $ErrorActionPreference = 'Continue'
        foreach ($p in $running) {
            $dir = Split-Path -Parent $p.Path
            $c = @((Join-Path $dir 'nerdiumctl.exe'), (Join-Path $dir 'wakuc.exe')) | Where-Object { Test-Path $_ } | Select-Object -First 1
            if (-not $c) { continue }
            foreach ($home_ in @($ConfigHome, (Join-Path $env:USERPROFILE '.config\nerdows'), $OldConfig)) {
                & $c --config-home $home_ quit 2>&1 | Out-Null
            }
        }
        $ErrorActionPreference = $saved
        Start-Sleep -Seconds 2
        Get-Process nerdium, nerdium-keys, waku, wakukeys -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    }

    if (-not (Test-VcRuntime)) {
        $redist = Join-Path $source 'vc_redist.x64.exe'
        if (Test-Path $redist) {
            Step 'Installing the Microsoft Visual C++ runtime (Windows asks for permission)'
            $p = Start-Process -FilePath $redist -ArgumentList '/install', '/passive', '/norestart' -Verb RunAs -PassThru -Wait
            if ($p.ExitCode -notin 0, 1638, 3010) { throw "The Visual C++ runtime installer failed ($($p.ExitCode))." }
        } else {
            Write-Warning 'The Microsoft Visual C++ runtime is missing; install it from https://aka.ms/vs/17/release/vc_redist.x64.exe'
        }
    }

    # The project was briefly called Nerdows: move such an install over (its autostart choice too).
    $legacy = Join-Path $env:LOCALAPPDATA 'Programs\Nerdows'
    $legacyAutostart = $false
    if (Test-Path -LiteralPath $legacy) {
        Step 'Moving your Nerdows install over to Nerdium'
        $legacyStartup = Join-Path ([Environment]::GetFolderPath('Startup')) 'Nerdows.lnk'
        $legacyAutostart = Test-Path $legacyStartup
        Remove-Item -LiteralPath $legacyStartup -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Programs')) 'Nerdows.lnk') -ErrorAction SilentlyContinue
        $drop = @($legacy, (Join-Path $legacy 'bin'))
        $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        [Environment]::SetEnvironmentVariable('Path', (@($userPath -split ';' | Where-Object { $_ -and ($drop -notcontains $_) }) -join ';'), 'User')
        [Environment]::SetEnvironmentVariable('NERDOWS_HOME', $null, 'User')
        Remove-Item -LiteralPath $legacy -Recurse -Force
    }
    $legacyConfig = Join-Path $env:USERPROFILE '.config\nerdows'
    if ((Test-Path (Join-Path $legacyConfig 'shell.qml')) -and -not (Test-Path (Join-Path $ConfigHome 'shell.qml'))) {
        Step "Copying your config from $legacyConfig"
        New-Item -ItemType Directory -Force $ConfigHome | Out-Null
        Copy-Item -Recurse -Force (Join-Path $legacyConfig '*') $ConfigHome
    }

    # 3. Files.
    Step "Installing Nerdium $version to $Dest"
    New-Item -ItemType Directory -Force $Dest | Out-Null
    robocopy $source $Dest /MIR /NFL /NDL /NJH /NJS /NP /XF vc_redist.x64.exe | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "Copying the files failed (robocopy $LASTEXITCODE)." }
    # Since 0.4.10 the bar is nerdium.exe. The package's waku.exe is a copy only for the installers
    # of 0.4.9 and before, so it is not kept.
    if (Test-Path (Join-Path $Dest 'nerdium.exe')) {
        Remove-Item -LiteralPath (Join-Path $Dest 'waku.exe') -Force -ErrorAction SilentlyContinue
    }
    $bar = Get-BarExe $Dest

    # 4. Environment, for this process and your account.
    # bin\ before the install folder: `nerdium` is the command (bin\nerdium.ps1), not the bar,
    # whose program is nerdium.exe in the install folder.
    Set-UserPathFirst @((Join-Path $Dest 'bin'), $Dest)
    [Environment]::SetEnvironmentVariable('NERDIUM_HOME', $Dest, 'User')
    [Environment]::SetEnvironmentVariable('WAKU_CONFIG_HOME', $ConfigHome, 'User')
    $env:NERDIUM_HOME = $Dest
    $env:WAKU_CONFIG_HOME = $ConfigHome

    # 5. Config home.
    if (-not (Test-Path (Join-Path $ConfigHome 'shell.qml'))) {
        New-Item -ItemType Directory -Force $ConfigHome | Out-Null
        if (Test-Path (Join-Path $OldConfig 'shell.qml')) {
            Step "Copying your existing waku config from $OldConfig"
            Copy-Item -Recurse -Force (Join-Path $OldConfig '*') $ConfigHome
        } else {
            Step "Writing the default bar to $ConfigHome"
            Copy-Item -Recurse -Force (Join-Path $Dest 'examples\nerdium\*') $ConfigHome
        }
    }

    # The nerdium folder in the config home is Nerdium's own (bar, dock, menu, pickers, monitor):
    # it is replaced on every install and update. shell.qml, nerdium.json and themes are yours.
    $module = Join-Path $ConfigHome 'nerdium'
    if (Test-Path -LiteralPath $module) { Remove-Item -LiteralPath $module -Recurse -Force }
    Copy-Item -Recurse (Join-Path $Dest 'examples\nerdium\nerdium') $module

    # A shell.qml written by Nerdium 0.1 or 0.2 (the bar in one file) moves to the Nerdium shell;
    # the old one is kept beside it. A shell.qml you wrote yourself is left alone.
    $shellQml = Join-Path $ConfigHome 'shell.qml'
    $oldText = if (Test-Path $shellQml) { [IO.File]::ReadAllText($shellQml) } else { '' }
    if ($oldText -match '// Your bar: one bar on the bottom edge of every screen, standing in for the Windows taskbar\.') {
        $backup = "$shellQml.nerdium-0.2.bak"
        Copy-Item -Force $shellQml $backup
        Copy-Item -Force (Join-Path $Dest 'examples\nerdium\shell.qml') $shellQml
        Step "Moved your bar to the Nerdium shell (the old shell.qml is in $(Split-Path -Leaf $backup))"
    }

    $themeTool = Join-Path $Dest 'bin\waku-theme.ps1'
    if (-not $NoFonts) {
        Step 'Installing JetBrainsMono Nerd Font'
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $themeTool fonts
    }

    $current = Join-Path $ConfigHome 'themes\.current'
    if (-not (Test-Path $current)) {
        Step "Installing the $Theme theme"
        if (Test-Path (Join-Path $ConfigHome "themes\$Theme")) {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $themeTool set $Theme
        } else {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $themeTool install $Theme
        }
    } else {
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $themeTool apply -NoWallpaper | Out-Null
    }

    # 6. Shortcuts.
    $programs = [Environment]::GetFolderPath('Programs')
    # --supervise: the bar is started again if it crashes (see nerdium.ps1 Start-Nerdium).
    New-Shortcut (Join-Path $programs 'Nerdium.lnk') $bar '--supervise'
    $startup = Join-Path ([Environment]::GetFolderPath('Startup')) 'Nerdium.lnk'
    if ($legacyAutostart -or (-not $NoAutostart -and (-not $Update -or (Test-Path $startup)))) {
        New-Shortcut $startup $bar '--supervise'
    }

    # 7. Start.
    if (-not $NoStart) {
        Step 'Starting Nerdium'
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $Dest 'bin\nerdium.ps1') start
    }

    if ($count) { Send-InstallCount }

    Write-Host ''
    Write-Host "Nerdium $version is installed." -ForegroundColor Green
    Write-Host '  nerdium theme catalog     themes you can install'
    Write-Host '  nerdium theme install <name>'
    Write-Host '  nerdium doctor            check the install'
    Write-Host "  Your bar: $ConfigHome\shell.qml  (open a new terminal for the nerdium command)"
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
}
