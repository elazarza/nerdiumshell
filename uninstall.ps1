<#
.SYNOPSIS
    Remove Nerdium. Your config (%USERPROFILE%\.config\nerdium) is kept unless -RemoveConfig.

.DESCRIPTION
    Stops Nerdium (the Windows taskbar comes back), removes its Start menu and sign-in shortcuts,
    its PATH entries, NERDIUM_HOME and WAKU_CONFIG_HOME, and %LOCALAPPDATA%\Programs\Nerdium. The
    JetBrainsMono Nerd Font and your wallpaper stay as they are.
#>
param([switch]$RemoveConfig)

$ErrorActionPreference = 'Stop'
$Dest = if ($env:NERDIUM_HOME) { $env:NERDIUM_HOME } else { Join-Path $env:LOCALAPPDATA 'Programs\Nerdium' }
$ConfigHome = Join-Path $env:USERPROFILE '.config\nerdium'

$wakuc = Join-Path $Dest 'nerdiumctl.exe'
if (-not (Test-Path $wakuc)) { $wakuc = Join-Path $Dest 'wakuc.exe' }
if (Test-Path $wakuc) {
    $ErrorActionPreference = 'Continue'   # "no bar is running" on stderr is not a failure
    & $wakuc --config-home $ConfigHome quit 2>&1 | Out-Null
    $ErrorActionPreference = 'Stop'
    Start-Sleep -Seconds 2
}
Get-Process nerdium, nerdium-keys, waku, wakukeys -ErrorAction SilentlyContinue | Where-Object { $_.Path -like "$Dest*" } | Stop-Process -Force -ErrorAction SilentlyContinue

# Windows, Windows Terminal and VS Code get the colours back that they had before Nerdium's themes.
$themeTool = Join-Path $Dest 'bin\waku-theme.ps1'
if (Test-Path (Join-Path $Dest 'bin\app-themes.ps1')) {
    & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $themeTool apps restore
    if ($LASTEXITCODE -ne 0) { Write-Warning "Some colours could not be put back; what they were is in $env:TEMP\nerdium-app-themes.json"; Copy-Item (Join-Path $env:LOCALAPPDATA 'Nerdium\app-themes.json') (Join-Path $env:TEMP 'nerdium-app-themes.json') -ErrorAction SilentlyContinue }
}

Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Programs')) 'Nerdium.lnk') -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path ([Environment]::GetFolderPath('Startup')) 'Nerdium.lnk') -ErrorAction SilentlyContinue

$drop = @($Dest, (Join-Path $Dest 'bin'))
$path = [Environment]::GetEnvironmentVariable('Path', 'User')
[Environment]::SetEnvironmentVariable('Path', (@($path -split ';' | Where-Object { $_ -and ($drop -notcontains $_) }) -join ';'), 'User')
[Environment]::SetEnvironmentVariable('NERDIUM_HOME', $null, 'User')
if ([Environment]::GetEnvironmentVariable('WAKU_CONFIG_HOME', 'User') -eq $ConfigHome) {
    [Environment]::SetEnvironmentVariable('WAKU_CONFIG_HOME', $null, 'User')
}

if (Test-Path -LiteralPath $Dest) { Remove-Item -LiteralPath $Dest -Recurse -Force }
$state = Join-Path $env:LOCALAPPDATA 'Nerdium'   # the update log
if (Test-Path -LiteralPath $state) { Remove-Item -LiteralPath $state -Recurse -Force }
if ($RemoveConfig -and (Test-Path -LiteralPath $ConfigHome)) { Remove-Item -LiteralPath $ConfigHome -Recurse -Force }

Write-Host 'Nerdium is removed.'
if (-not $RemoveConfig) { Write-Host "Your config is still in $ConfigHome (-RemoveConfig deletes it)." }
