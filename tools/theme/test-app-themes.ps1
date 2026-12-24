<#
.SYNOPSIS
    Tests "waku-theme apps" (app-themes.ps1) on settings files and a registry key of its own.

.DESCRIPTION
    Your Windows colours, Windows Terminal and VS Code are not touched: the test points LOCALAPPDATA,
    APPDATA and the config home at a temporary folder and the registry at HKCU:\Software\NerdiumTest-<id>,
    and removes both. Exit 1 when something is wrong.
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$tool = Join-Path $PSScriptRoot 'waku-theme.ps1'
$id = [Guid]::NewGuid().ToString('N').Substring(0, 8)
$tmp = Join-Path ([IO.Path]::GetTempPath()) "nerdium-apps-$id"
$registry = "HKCU:\Software\NerdiumTest-$id"
$old = @{}
foreach ($n in 'LOCALAPPDATA', 'APPDATA', 'WAKU_CONFIG_HOME', 'NERDIUM_APPS_REGISTRY') { $old[$n] = [Environment]::GetEnvironmentVariable($n) }
$script:bad = 0
function Check([string]$What, [bool]$Ok) { if (-not $Ok) { $script:bad++; Write-Host "FAIL $What" } }
function Apps([string]$Verb = 'sync') { $o = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $tool apps $Verb 2>&1 | Out-String; $script:exit = $LASTEXITCODE; return $o }
function Switches([string]$Json) { [IO.File]::WriteAllText("$env:WAKU_CONFIG_HOME\nerdium.json", "{ `"apps`": $Json }") }
function Theme([string]$Name) { [IO.File]::WriteAllText("$env:WAKU_CONFIG_HOME\themes\.current", $Name) }
function Plain([string]$File) { return ([IO.File]::ReadAllText($File) -replace '(?m)^\s*//.*$', '' -replace ',(\s*[}\]])', '$1' | ConvertFrom-Json) }
function Snapshot { return (@($terminal, $code | ForEach-Object { [IO.File]::ReadAllText($_) }) + @(Get-ChildItem -Recurse $registry | ForEach-Object { $k = $_; $k.GetValueNames() | Sort-Object | ForEach-Object { "$($k.Name)|$_=$($k.GetValue($_) -join ',')" } })) -join "`n" }

try {
    $env:LOCALAPPDATA = "$tmp\Local"; $env:APPDATA = "$tmp\Roaming"; $env:WAKU_CONFIG_HOME = "$tmp\config"; $env:NERDIUM_APPS_REGISTRY = $registry
    $terminal = "$tmp\Local\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    $code = "$tmp\Roaming\Code\User\settings.json"
    New-Item -ItemType Directory -Force (Split-Path $terminal), (Split-Path $code), "$tmp\config\themes" | Out-Null
    foreach ($tier in 'bundled', 'nerdium', 'config-only') { Get-ChildItem "$root\themes\$tier" -Directory | ForEach-Object { $d = New-Item -ItemType Directory "$tmp\config\themes\$($_.Name)"; Get-ChildItem $_.FullName -File -Filter *.toml | Copy-Item -Destination $d } }
    $terminalText = "{`r`n    // my terminal, `"quoted`" { here`r`n    `"copyOnSelect`": false,`r`n    `"profiles`": {`r`n        `"defaults`": { `"colorScheme`": `"Ubuntu`" },`r`n        `"list`": [ { `"name`": `"a // b`" }, ]`r`n    },`r`n    `"schemes`": [],`r`n    `"themes`": [ { `"name`": `"mine`" } ]`r`n}`r`n"
    $codeText = "{`n  `"editor.fontSize`": 13, // big`n  `"workbench.colorCustomizations`": {`n    `"editor.background`": `"#123456`"`n  },`n  /* last */`n  `"files.eol`": `"\n`",`n}`n"
    [IO.File]::WriteAllText($terminal, $terminalText); [IO.File]::WriteAllText($code, $codeText)
    $personalize = "$registry\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"
    New-Item -Force $personalize | Out-Null
    Set-ItemProperty $personalize AppsUseLightTheme 1; Set-ItemProperty $personalize SystemUsesLightTheme 1
    New-Item -Force "$registry\Software\Microsoft\Windows\DWM" | Out-Null
    New-ItemProperty "$registry\Software\Microsoft\Windows\DWM" AccentColor -PropertyType DWord -Value (-8323224) | Out-Null
    $before = Snapshot

    # Without settings: Windows and Terminal on, VS Code off.
    Theme 'aurora-veil'
    $o = Apps
    Check "sync runs: $o" ($script:exit -eq 0)
    $t = Plain $terminal
    Check 'terminal scheme' ($t.profiles.defaults.colorScheme -eq 'Nerdium' -and @($t.schemes | Where-Object name -eq 'Nerdium')[0].background -eq '#07111d')
    Check 'terminal theme beside your own' ($t.theme -eq 'Nerdium' -and @($t.themes).Count -eq 2)
    Check 'terminal keeps the comment' ([IO.File]::ReadAllText($terminal).Contains('// my terminal, "quoted" { here'))
    Check 'dark mode' ((Get-ItemProperty $personalize).AppsUseLightTheme -eq 0)
    $got = (Get-ItemProperty "$registry\Software\Microsoft\Windows\DWM").AccentColor
    Check "accent: $got" ([uint32]$got -eq [BitConverter]::ToUInt32([byte[]]@(0x3d, 0xff, 0xb0, 255), 0))
    Check 'accent palette' (@((Get-ItemProperty "$registry\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent").AccentPalette).Count -eq 32)
    Check 'VS Code is off by default' ([IO.File]::ReadAllText($code) -ceq $codeText)

    # The same theme again writes nothing, so a change by hand stays.
    Set-ItemProperty $personalize AppsUseLightTheme 1
    [void](Apps); Check 'the same theme is not written twice' ((Get-ItemProperty $personalize).AppsUseLightTheme -eq 1)
    Set-ItemProperty $personalize AppsUseLightTheme 0

    # VS Code on; then every theme in turn.
    Switches '{ "vscode": true }'
    foreach ($n in (Get-ChildItem "$tmp\config\themes" -Directory).Name) {
        Theme $n
        $o = Apps
        Check "$n applies: $o" ($script:exit -eq 0)
        $scheme = @((Plain $terminal).schemes)
        Check "${n}: one scheme" ($scheme.Count -eq 1)
        $wrong = @($scheme[0].PSObject.Properties | Where-Object { $_.Name -ne 'name' -and $_.Value -notmatch '^#[0-9a-f]{6}$' })
        Check "${n}: terminal colours $($wrong.Name)" ($wrong.Count -eq 0 -and @($scheme[0].PSObject.Properties).Count -eq 21)
        $custom = (([IO.File]::ReadAllText($code) -replace '(?m)//.*$', '' -replace '/\*.*?\*/', '' -replace ',(\s*[}\]])', '$1') | ConvertFrom-Json).'workbench.colorCustomizations'
        Check "${n}: your VS Code colour stays" ($custom.'editor.background' -eq '#123456')
        Check "${n}: VS Code colours" (@($custom.PSObject.Properties | Where-Object { $_.Value -notmatch '^#([0-9a-f]{6}|[0-9a-f]{8})$' }).Count -eq 0 -and @($custom.PSObject.Properties).Count -gt 80)
    }

    # Off: byte for byte what was there.
    Switches '{ "windows": false, "terminal": false, "vscode": false }'
    [void](Apps)
    $after = Snapshot
    Check 'switching off puts everything back' ($after -ceq $before)
    if ($after -cne $before) { Write-Host $after }

    # What you changed since is yours.
    Switches '{ "vscode": true }'; Theme 'matrix'; [void](Apps)
    [IO.File]::WriteAllText($terminal, [IO.File]::ReadAllText($terminal).Replace('"colorScheme": "Nerdium"', '"colorScheme": "Campbell"'))
    New-ItemProperty "$registry\Software\Microsoft\Windows\DWM" AccentColor -PropertyType DWord -Value 7 -Force | Out-Null
    [void](Apps 'restore')
    Check 'your scheme stays' ((Plain $terminal).profiles.defaults.colorScheme -eq 'Campbell')
    Check 'your accent stays' ((Get-ItemProperty "$registry\Software\Microsoft\Windows\DWM").AccentColor -eq 7)
    Check 'VS Code is as it was' ([IO.File]::ReadAllText($code) -ceq $codeText)

    # A settings file that is not JSON is left alone, and the others still get their colours.
    Switches '{ "vscode": true }'
    [IO.File]::WriteAllText($terminal, '{ "profiles": { "defaults": ')
    $o = Apps
    Check 'a broken file is reported' ($script:exit -eq 1 -and $o -match 'Windows Terminal')
    Check 'a broken file is left alone' ([IO.File]::ReadAllText($terminal) -ceq '{ "profiles": { "defaults": ')
    Check 'the others are themed' ([IO.File]::ReadAllText($code).Contains('titleBar.activeBackground'))
    [void](Apps 'restore')

    # Hardly any settings yet.
    [IO.File]::WriteAllText($terminal, '{}'); Remove-Item $code
    $o = Apps
    Check "nearly empty settings: $o" ((Plain $terminal).profiles.defaults.colorScheme -eq 'Nerdium' -and (Plain $code).'workbench.colorCustomizations'.focusBorder)
    [void](Apps 'restore')
    Check 'and back' (-not (Plain $terminal).PSObject.Properties['theme'] -and @((Plain $code).PSObject.Properties).Count -eq 0)
} finally {
    foreach ($n in $old.Keys) { [Environment]::SetEnvironmentVariable($n, $old[$n]) }
    Remove-Item -LiteralPath $registry -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
if ($script:bad) { Write-Host "$($script:bad) problem(s)."; exit 1 }
Write-Host 'App themes OK.'
