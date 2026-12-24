<#
.SYNOPSIS
    Assemble the Nerdium package (a folder, and optionally a zip) from a waku deploy folder.

.DESCRIPTION
    Layout of the package (and of the install, %LOCALAPPDATA%\Programs\Nerdium):
      nerdium.exe, nerdiumctl.exe, nerdium-keys.exe, Qt runtime, modules\   the engine, from
                  dist\waku: its waku.exe, wakuc.exe and wakukeys.exe under Nerdium's names
      waku.exe    a copy of nerdium.exe for one release, so the installers of 0.4.9 and before
                  (which check for waku.exe) accept the package; install.ps1 does not keep it
      bin\        nerdium.ps1/.cmd, waku-theme.ps1/.cmd, app-themes.ps1
      themes\     sources.json, nerdium\, bundled\, config-only\, CREDITS.md, README.md
      examples\nerdium\   the default bar
      templates\theme\    the starting point of `nerdium theme new`
      install.ps1, uninstall.ps1, VERSION, README.md, LICENSE, CREDITS.md, THIRD_PARTY_NOTICES.md

.EXAMPLE
    tools\nerdium\package.ps1 -Dist dist\waku -Out out\nerdium -Version 0.1.0 -Zip
#>
param(
    [Parameter(Mandatory)] [string]$Dist,
    [Parameter(Mandatory)] [string]$Out,
    [string]$Version = 'dev',
    [switch]$Zip
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
if (-not (Test-Path (Join-Path $Dist 'waku.exe'))) { throw "No waku.exe in ${Dist}: build the 'deploy' target first." }

if (Test-Path -LiteralPath $Out) { Remove-Item -LiteralPath $Out -Recurse -Force }
New-Item -ItemType Directory -Force $Out | Out-Null
Copy-Item -Recurse -Force (Join-Path $Dist '*') $Out
# The engine's programs under Nerdium's names (their version resources say Nerdium too, which is
# what Task Manager shows): the bar, the console client and the key daemon.
Rename-Item (Join-Path $Out 'waku.exe') 'nerdium.exe'
Rename-Item (Join-Path $Out 'wakuc.exe') 'nerdiumctl.exe'
Rename-Item (Join-Path $Out 'wakukeys.exe') 'nerdium-keys.exe'
# Updates from 0.4.9 and before run the old installer first, which looks for waku.exe before it
# hands over to this package's install.ps1. Drop this copy once those versions are gone.
Copy-Item (Join-Path $Out 'nerdium.exe') (Join-Path $Out 'waku.exe')

$bin = New-Item -ItemType Directory -Force (Join-Path $Out 'bin')
Copy-Item (Join-Path $root 'tools\nerdium\nerdium.ps1') $bin
Copy-Item (Join-Path $root 'tools\theme\waku-theme.ps1') $bin
Copy-Item (Join-Path $root 'tools\theme\app-themes.ps1') $bin
# The monitor's process list.
Copy-Item (Join-Path $root 'tools\nerdium\sampler.ps1') $bin
foreach ($name in 'nerdium', 'waku-theme') {
    $cmd = "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0$name.ps1`" %*`r`n"
    [IO.File]::WriteAllText((Join-Path $bin "$name.cmd"), $cmd, (New-Object Text.ASCIIEncoding))
}

$themes = New-Item -ItemType Directory -Force (Join-Path $Out 'themes')
foreach ($item in 'sources.json', 'CREDITS.md', 'README.md', 'nerdium', 'bundled', 'config-only') {
    $p = Join-Path $root "themes\$item"
    if (Test-Path $p) { Copy-Item -Recurse $p $themes }
}

$examples = New-Item -ItemType Directory -Force (Join-Path $Out 'examples')
Copy-Item -Recurse (Join-Path $root 'examples\nerdium') $examples

# Icon packs: one JSON per pack, read by the Nerdium shell.
Copy-Item -Recurse (Join-Path $root 'iconpacks') $Out

# `nerdium theme new` copies templates\theme.
$templates = New-Item -ItemType Directory -Force (Join-Path $Out 'templates')
Copy-Item -Recurse (Join-Path $root 'templates\theme') $templates

foreach ($f in 'install.ps1', 'uninstall.ps1', 'README.md', 'LICENSE', 'CREDITS.md', 'THIRD_PARTY_NOTICES.md') {
    Copy-Item (Join-Path $root $f) $Out
}
[IO.File]::WriteAllText((Join-Path $Out 'VERSION'), "$Version`n", (New-Object Text.UTF8Encoding($false)))

Write-Host "Package: $Out"
if ($Zip) {
    $zipPath = Join-Path (Split-Path -Parent $Out) "nerdium-$Version-x64.zip"
    if (Test-Path $zipPath) { Remove-Item $zipPath }
    Compress-Archive -Path (Join-Path $Out '*') -DestinationPath $zipPath -CompressionLevel Optimal
    $hash = (Get-FileHash -Algorithm SHA256 $zipPath).Hash.ToLowerInvariant()
    [IO.File]::WriteAllText("$zipPath.sha256", "$hash  $(Split-Path -Leaf $zipPath)`n", (New-Object Text.ASCIIEncoding))
    Write-Host "Zip: $zipPath ($hash)"
}
