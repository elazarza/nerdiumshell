<#
.SYNOPSIS
    Remove Nerdows. Your config (%USERPROFILE%\.config\nerdows) is kept unless -RemoveConfig.

.DESCRIPTION
    Stops Nerdows (the Windows taskbar comes back), removes its Start menu and sign-in shortcuts,
    its PATH entries, NERDOWS_HOME and WAKU_CONFIG_HOME, and %LOCALAPPDATA%\Programs\Nerdows. The
    JetBrainsMono Nerd Font and your wallpaper stay as they are.
#>
param([switch]$RemoveConfig)

$ErrorActionPreference = 'Stop'
$Dest = if ($env:NERDOWS_HOME) { $env:NERDOWS_HOME } else { Join-Path $env:LOCALAPPDATA 'Programs\Nerdows' }
$ConfigHome = Join-Path $env:USERPROFILE '.config\nerdows'

$wakuc = Join-Path $Dest 'wakuc.exe'
if (Test-Path $wakuc) { & $wakuc quit 2>$null | Out-Null; Start-Sleep -Seconds 2 }
Get-Process waku, wakukeys -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Dest*" } | Stop-Process -Force -ErrorAction SilentlyContinue

Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Programs')) 'Nerdows.lnk') -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Startup')) 'Nerdows.lnk') -ErrorAction SilentlyContinue

$drop = @($Dest, (Join-Path $Dest 'bin'))
$path = [Environment]::GetEnvironmentVariable('Path', 'User')
[Environment]::SetEnvironmentVariable('Path', (@($path -split ';' | Where-Object { $_ -and ($drop -notcontains $_) }) -join ';'), 'User')
[Environment]::SetEnvironmentVariable('NERDOWS_HOME', $null, 'User')
if ([Environment]::GetEnvironmentVariable('WAKU_CONFIG_HOME', 'User') -eq $ConfigHome) {
    [Environment]::SetEnvironmentVariable('WAKU_CONFIG_HOME', $null, 'User')
}

if (Test-Path -LiteralPath $Dest) { Remove-Item -LiteralPath $Dest -Recurse -Force }
if ($RemoveConfig -and (Test-Path -LiteralPath $ConfigHome)) { Remove-Item -LiteralPath $ConfigHome -Recurse -Force }

Write-Host 'Nerdows is removed.'
if (-not $RemoveConfig) { Write-Host "Your config is still in $ConfigHome (-RemoveConfig deletes it)." }
