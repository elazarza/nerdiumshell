<#
.SYNOPSIS
    Put the waku-theme command on your PATH (per user, no admin) and install its font.

.DESCRIPTION
    Copies waku-theme.ps1 to %LOCALAPPDATA%\waku\bin, writes a waku-theme.cmd beside it so the
    command works from cmd, PowerShell and the Run box, and adds that folder to your user PATH.
    Then installs JetBrainsMono Nerd Font for the current user ("waku-theme fonts"): Omarchy's font,
    and the font waku draws the Wi-Fi, Ethernet and VPN icons with. -NoFonts skips that.
    Run it again after pulling a new version.
#>
param([switch]$NoFonts)

$ErrorActionPreference = 'Stop'
$bin = Join-Path $env:LOCALAPPDATA 'waku\bin'
New-Item -ItemType Directory -Force $bin | Out-Null
Copy-Item -Force (Join-Path $PSScriptRoot 'waku-theme.ps1') $bin
Copy-Item -Force (Join-Path $PSScriptRoot 'app-themes.ps1') $bin

$cmd = "@echo off`r`npowershell.exe -NoProfile -ExecutionPolicy Bypass -File `"%~dp0waku-theme.ps1`" %*`r`n"
[IO.File]::WriteAllText((Join-Path $bin 'waku-theme.cmd'), $cmd, (New-Object Text.ASCIIEncoding))

$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not (($userPath -split ';') -contains $bin)) {
    [Environment]::SetEnvironmentVariable('Path', ($(if ($userPath) { "$userPath;" } else { '' }) + $bin), 'User')
    Write-Host "Added $bin to your PATH. Open a new terminal to use waku-theme."
}
Write-Host "Installed waku-theme in $bin"

if (-not $NoFonts) { & (Join-Path $bin 'waku-theme.ps1') fonts }
