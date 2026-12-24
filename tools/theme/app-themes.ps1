<#
    The active theme in Windows and in other programs. waku-theme.ps1 loads this file for
    "waku-theme apps ..." and lends it its helpers (Read-Toml, Get-Value, ConvertFrom-Color, ...).

        waku-theme apps sync       every switch in nerdium.json (apps.*): on = the theme's colours,
                                   off = what was there before
        waku-theme apps restore    everything back as it was, whatever the switches say
        waku-theme apps status     what is themed now

    The rules, for every program:
    - What was there before is saved first, in %LOCALAPPDATA%\Nerdium\app-themes.json.
    - Switching off puts back only what still has the value written here: a colour you have changed
      by hand since is yours and stays.
    - The same theme is not written twice, so a change of yours also lasts until the next theme.
    - A settings file is edited in place, value by value: comments, order and layout stay. A file
      that does not read as JSON is left alone.
#>

$AppsStateFile = Join-Path $env:LOCALAPPDATA 'Nerdium\app-themes.json'
# Tests write below another key.
$AppsRegistry = if ($env:NERDIUM_APPS_REGISTRY) { $env:NERDIUM_APPS_REGISTRY } else { 'HKCU:' }

# ---------------------------------------------------------------- colours

function Join-Color($A, $B, [double]$Amount) {
    $mix = { param($x, $y) [int][Math]::Round($x + ($y - $x) * $Amount) }
    return @{ R = (& $mix $A.R $B.R); G = (& $mix $A.G $B.G); B = (& $mix $A.B $B.B); A = 255 }
}

function Get-Luminance($C) { return (0.299 * $C.R + 0.587 * $C.G + 0.114 * $C.B) / 255 }

# The theme as the colours a program needs, "#rrggbb" each.
function Get-AppPalette([string]$Name) {
    $dir = Get-ThemeDir $Name
    $base = Get-Palette $dir
    $t = Read-Toml (Join-Path $dir 'colors.toml')
    $al = Read-Toml (Join-Path $dir 'alacritty.toml')
    $hex = {
        param([string[]]$Keys, [string[]]$Alacritty, $Default)
        foreach ($v in @((Get-Value $t $Keys), (Get-Value $al $Alacritty), $Default)) {
            $c = if ($v) { ConvertFrom-Color "$v" } else { $null }
            if ($c) { $c.A = 255; return (Format-Color $c) }
        }
    }
    $p = [ordered]@{ name = $Name }
    $p.background = & $hex @('background') @('colors.primary.background') $base.Background
    $p.foreground = & $hex @('foreground') @('colors.primary.foreground') $base.Foreground
    $bg = ConvertFrom-Color $p.background
    $fg = ConvertFrom-Color $p.foreground
    $mode = if ($t.ContainsKey('mode')) { "$($t['mode'])" } else { '' }
    $p.light = if ($mode) { $mode -eq 'light' } else { (Get-Luminance $bg) -gt 0.55 }
    $p.accent = & $hex @('accent') @() $base.Accent
    $p.surface = & $hex @('lighter_background') @() (Format-Color (Join-Color $bg $fg 0.07))
    $p.deep = & $hex @('dark_background') @() (Format-Color (Join-Color $bg @{ R = 0; G = 0; B = 0 } 0.15))
    $p.selection = & $hex @('selection', 'selection_background') @('colors.selection.background') (Format-Color (Join-Color $bg $fg 0.2))
    $p.muted = & $hex @('muted', 'dark_foreground', 'color8') @('colors.bright.black') (Format-Color (Join-Color $bg $fg 0.55))
    $p.cursor = & $hex @('cursor') @('colors.cursor.cursor') $p.accent
    # The sixteen terminal colours: Omarchy 4 names, color0-15, or the Alacritty palette.
    $defaults = @{ red = '#e5484d'; green = '#38c172'; yellow = '#f0c36d'; blue = '#5b8def'; magenta = '#c678dd'; cyan = '#4fb8c4' }
    $i = 1
    foreach ($n in 'red', 'green', 'yellow', 'blue', 'magenta', 'cyan') {
        $p[$n] = & $hex @($n, "color$i") @("colors.normal.$n") $defaults[$n]
        $p["bright_$n"] = & $hex @("bright_$n", "color$($i + 8)") @("colors.bright.$n") $p[$n]
        $i++
    }
    $p.black = & $hex @('black', 'color0') @('colors.normal.black') $p.surface
    $p.bright_black = & $hex @('bright_black', 'color8') @('colors.bright.black') $p.muted
    $p.white = & $hex @('white', 'color7') @('colors.normal.white') $p.foreground
    $p.bright_white = & $hex @('bright_white', 'color15', 'bright_foreground') @('colors.bright.white') $p.foreground
    # Text on the accent.
    $a = ConvertFrom-Color $p.accent
    $p.onAccent = if ((Get-Luminance $a) -gt 0.55) { '#111111' } else { '#ffffff' }
    return $p
}

# ---------------------------------------------------------------- settings files (JSON with comments)

$JsonToken = [regex]'"(?:[^"\\]|\\.)*"|//[^\r\n]*|/\*[\s\S]*?\*/|[{}\[\],:]|[^\s{}\[\],:"/]+|\S'

# The text as nodes with their places in it: { Kind = object|array|value; Start; End; Items }, an
# object's items being { Key; Start; Node }. Throws when the text is not JSON.
function Read-JsonTree([string]$Text) {
    $script:JsonTokens = @($JsonToken.Matches($Text) | Where-Object { -not $_.Value.StartsWith('//') -and -not $_.Value.StartsWith('/*') })
    $script:JsonAt = 0
    $tree = Read-JsonNode
    if ($script:JsonAt -ne $script:JsonTokens.Count) { throw 'text after the end' }
    return $tree
}

function Read-JsonToken {
    if ($script:JsonAt -ge $script:JsonTokens.Count) { throw 'the text ends too early' }
    return $script:JsonTokens[$script:JsonAt++]
}

function Read-JsonNode {
    $t = Read-JsonToken
    $items = New-Object System.Collections.ArrayList
    if ($t.Value -ne '{' -and $t.Value -ne '[') {
        if ($t.Value -notmatch '^("[\s\S]*"|true|false|null|-?\d[\d.eE+-]*)$') { throw "unexpected $($t.Value)" }
        return @{ Kind = 'value'; Start = $t.Index; End = $t.Index + $t.Length; Items = $items }
    }
    $isObject = $t.Value -eq '{'
    $close = if ($isObject) { '}' } else { ']' }
    while ($true) {
        if ($script:JsonAt -lt $script:JsonTokens.Count -and $script:JsonTokens[$script:JsonAt].Value -eq $close) { break }
        if ($isObject) {
            $key = Read-JsonToken
            if (-not $key.Value.StartsWith('"')) { throw "expected a name, found $($key.Value)" }
            if ((Read-JsonToken).Value -ne ':') { throw "no value for $($key.Value)" }
            $node = Read-JsonNode
            [void]$items.Add(@{ Key = (ConvertFrom-Json "[$($key.Value)]")[0]; Start = $key.Index; Node = $node })
        } else {
            $node = Read-JsonNode
            [void]$items.Add(@{ Key = $null; Start = $node.Start; Node = $node })
        }
        $next = if ($script:JsonAt -lt $script:JsonTokens.Count) { $script:JsonTokens[$script:JsonAt].Value } else { '' }
        if ($next -eq ',') { $script:JsonAt++ } elseif ($next -ne $close) { throw "expected , or $close" }
    }
    $end = Read-JsonToken
    return @{ Kind = $(if ($isObject) { 'object' } else { 'array' }); Start = $t.Index; End = $end.Index + 1; Items = $items }
}

# The item named $Key; a name given twice counts as its last, as the programs read it.
function Find-JsonItem($Node, [string]$Key) {
    if ($Node.Kind -ne 'object') { return $null }
    $found = $null
    foreach ($i in $Node.Items) { if ($i.Key -ceq $Key) { $found = $i } }
    return $found
}

function Find-JsonNode([string]$Text, [string[]]$Path) {
    $node = Read-JsonTree $Text
    foreach ($k in $Path) {
        $item = Find-JsonItem $node $k
        if (-not $item) { return $null }
        $node = $item.Node
    }
    return $node
}

# The value at $Path as it is written, $null when there is none.
function Get-JsonRaw([string]$Text, [string[]]$Path) {
    $node = Find-JsonNode $Text $Path
    if (-not $node) { return $null }
    return $Text.Substring($node.Start, $node.End - $node.Start)
}

# Adds $Entry ('"key": value', or a value in an array) after the last item of $Node.
function Add-JsonEntry([string]$Text, $Node, [string]$Entry) {
    $nl = if ($Text.Contains("`r`n")) { "`r`n" } else { "`n" }
    $lineStart = $Text.LastIndexOf("`n", $Node.Start) + 1
    $outer = [regex]::Match($Text.Substring($lineStart), '^[ \t]*').Value
    if ($Node.Items.Count -gt 0) {
        $last = $Node.Items[$Node.Items.Count - 1]
        $from = $Text.LastIndexOf("`n", $last.Start) + 1
        $indent = if ($from -gt $Node.Start) { [regex]::Match($Text.Substring($from), '^[ \t]*').Value } else { "$outer    " }
        return $Text.Insert($last.Node.End, ",$nl$indent" + ($Entry -replace "`r?`n", "$nl$indent"))
    }
    $indent = "$outer    "
    $body = "$nl$indent" + ($Entry -replace "`r?`n", "$nl$indent") + "$nl$outer"
    return $Text.Substring(0, $Node.Start + 1) + $body + $Text.Substring($Node.End - 1)
}

# Sets $Path to $Raw (JSON text); objects missing on the way are made.
function Set-JsonRaw([string]$Text, [string[]]$Path, [string]$Raw) {
    $node = Read-JsonTree $Text
    for ($i = 0; $i -lt $Path.Count; $i++) {
        if ($node.Kind -ne 'object') { throw "$($Path[0..$i] -join '.') is not where it should be" }
        $item = Find-JsonItem $node $Path[$i]
        if (-not $item) {
            $value = $Raw
            for ($j = $Path.Count - 1; $j -gt $i; $j--) { $value = "{`n    $(ConvertTo-Json $Path[$j]): $($value -replace "`n", "`n    ")`n}" }
            return (Add-JsonEntry $Text $node "$(ConvertTo-Json $Path[$i]): $value")
        }
        $node = $item.Node
    }
    return $Text.Substring(0, $node.Start) + $Raw + $Text.Substring($node.End)
}

# Takes item $Index out of $Node, with its comma.
function Remove-JsonEntry([string]$Text, $Node, [int]$Index) {
    $item = $Node.Items[$Index]
    if ($Index -gt 0) {
        $from = $Node.Items[$Index - 1].Node.End
        $between = $Text.Substring($from, $item.Start - $from)
        # A comment of yours before it stays.
        if ($between -match '^\s*,\s*$') { return $Text.Remove($from, $item.Node.End - $from) }
        $comma = [regex]::Match($Text.Substring($item.Node.End), '^\s*,')
        if ($comma.Success) { return $Text.Remove($item.Start, $item.Node.End + $comma.Length - $item.Start) }
        return $Text.Remove($item.Start, $item.Node.End - $item.Start)   # a comma before the end is allowed
    }
    if ($Node.Items.Count -gt 1) { return $Text.Remove($item.Start, $Node.Items[1].Start - $item.Start) }
    return $Text.Substring(0, $Node.Start + 1) + $Text.Substring($Node.End - 1)
}

function Remove-JsonPath([string]$Text, [string[]]$Path) {
    $parent = if ($Path.Count -gt 1) { Find-JsonNode $Text $Path[0..($Path.Count - 2)] } else { Read-JsonTree $Text }
    if (-not $parent -or $parent.Kind -ne 'object') { return $Text }
    for ($i = $parent.Items.Count - 1; $i -ge 0; $i--) {
        if ($parent.Items[$i].Key -ceq $Path[-1]) { return (Remove-JsonEntry $Text $parent $i) }
    }
    return $Text
}

# The entries of the array at $Path whose "name" is $Name go; $Raw, when given, is added.
function Set-JsonNamed([string]$Text, [string[]]$Path, [string]$Name, [string]$Raw) {
    $node = Find-JsonNode $Text $Path
    if ($node -and $node.Kind -ne 'array') { throw "$($Path -join '.') is not a list" }
    if ($node) {
        for ($i = $node.Items.Count - 1; $i -ge 0; $i--) {
            $n = Find-JsonItem $node.Items[$i].Node 'name'
            if ($n -and $Text.Substring($n.Node.Start, $n.Node.End - $n.Node.Start) -ceq (ConvertTo-Json $Name)) {
                $Text = Remove-JsonEntry $Text $node $i
                $node = Find-JsonNode $Text $Path
            }
        }
    }
    if (-not $Raw) { return $Text }
    if (-not $node) { return (Set-JsonRaw $Text $Path "[`n    $($Raw -replace "`n", "`n    ")`n]") }
    return (Add-JsonEntry $Text $node $Raw)
}

function Read-SettingsFile([string]$Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $bom = $bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF
    $text = (New-Object Text.UTF8Encoding($false, $true)).GetString($bytes, $(if ($bom) { 3 } else { 0 }), $bytes.Length - $(if ($bom) { 3 } else { 0 }))
    return @{ Text = $text; Bom = $bom }
}

function Write-SettingsFile([string]$Path, $File, [string]$Text) {
    [void](Read-JsonTree $Text)   # never write what would not read back
    if ($Text -ceq $File.Text) { return }
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($File.Bom)))
}

function ConvertTo-JsonLines($Pairs) {
    $lines = foreach ($k in $Pairs.Keys) { "    $(ConvertTo-Json $k): $(ConvertTo-Json $Pairs[$k] -Compress)" }
    return "{`n$($lines -join ",`n")`n}"
}

# ---------------------------------------------------------------- Windows: dark or light, accent

$PersonalizeKey = 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$AccentKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
$DwmKey = 'Software\Microsoft\Windows\DWM'

# A colour as the registry's 0xAABBGGRR, the signed number PowerShell writes to a DWORD.
function ConvertTo-Abgr($C) { return [BitConverter]::ToInt32([byte[]]@($C.R, $C.G, $C.B, 255), 0) }
function ConvertTo-Argb($C, [int]$Alpha) { return [BitConverter]::ToInt32([byte[]]@($C.B, $C.G, $C.R, $Alpha), 0) }

function Get-WindowsValues($P) {
    $accent = ConvertFrom-Color $P.accent
    $white = @{ R = 255; G = 255; B = 255 }
    $black = @{ R = 0; G = 0; B = 0 }
    # Light 3 to 1, the accent, dark 1 to 3. Programs draw with light 2 in dark mode and with dark 1
    # in light mode, so the theme's accent stands there as well as in the middle.
    $shades = if ($P.light) {
        @((Join-Color $accent $white 0.6), (Join-Color $accent $white 0.4), (Join-Color $accent $white 0.2), $accent, $accent, (Join-Color $accent $black 0.2), (Join-Color $accent $black 0.4))
    } else {
        @((Join-Color $accent $white 0.3), $accent, (Join-Color $accent $black 0.06), $accent, (Join-Color $accent $black 0.2), (Join-Color $accent $black 0.4), (Join-Color $accent $black 0.6))
    }
    [byte[]]$palette = @($shades | ForEach-Object { $_.R; $_.G; $_.B; 0 }) + @(0x88, 0x17, 0x98, 0)
    $light = [int][bool]$P.light
    return @(
        @{ Key = $PersonalizeKey; Name = 'AppsUseLightTheme'; Type = 'DWord'; Value = $light }
        @{ Key = $PersonalizeKey; Name = 'SystemUsesLightTheme'; Type = 'DWord'; Value = $light }
        # Windows picks an accent from every new wallpaper otherwise.
        @{ Key = 'Control Panel\Desktop'; Name = 'AutoColorization'; Type = 'DWord'; Value = 0 }
        @{ Key = $AccentKey; Name = 'AccentPalette'; Type = 'Binary'; Value = $palette }
        @{ Key = $AccentKey; Name = 'AccentColorMenu'; Type = 'DWord'; Value = (ConvertTo-Abgr $accent) }
        @{ Key = $AccentKey; Name = 'StartColorMenu'; Type = 'DWord'; Value = (ConvertTo-Abgr $shades[4]) }
        @{ Key = $DwmKey; Name = 'AccentColor'; Type = 'DWord'; Value = (ConvertTo-Abgr $accent) }
        @{ Key = $DwmKey; Name = 'ColorizationColor'; Type = 'DWord'; Value = (ConvertTo-Argb $accent 0xC4) }
        @{ Key = $DwmKey; Name = 'ColorizationAfterglow'; Type = 'DWord'; Value = (ConvertTo-Argb $accent 0xC4) }
    )
}

# A registry value as text ('' when it is not there), to save and to compare.
function Get-RegistryText([string]$Key, [string]$Name) {
    $item = Get-Item -LiteralPath (Join-Path "$AppsRegistry\" $Key) -ErrorAction SilentlyContinue
    if (-not $item -or $item.GetValueNames() -notcontains $Name) { return '' }
    $v = $item.GetValue($Name)
    if ($v -is [byte[]]) { return 'Binary:' + [Convert]::ToBase64String($v) }
    return "$($item.GetValueKind($Name)):$v"
}

function Set-RegistryText([string]$Key, [string]$Name, [string]$Text) {
    $path = Join-Path "$AppsRegistry\" $Key
    if ($Text -eq '') { Remove-ItemProperty -LiteralPath $path -Name $Name -ErrorAction SilentlyContinue; return }
    if (-not (Test-Path -LiteralPath $path)) { New-Item -Path $path -Force | Out-Null }
    $kind, $v = $Text -split ':', 2
    $value = switch ($kind) { 'Binary' { , [Convert]::FromBase64String($v) } 'DWord' { [int]$v } default { $v } }
    New-ItemProperty -LiteralPath $path -Name $Name -PropertyType $kind -Value $value -Force | Out-Null
}

# Tells running programs that the colours changed, as the Settings app does.
function Send-ColorsChanged {
    if ($env:NERDIUM_APPS_REGISTRY) { return }
    Add-Type -Namespace Nerdium -Name Broadcast -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll", CharSet = System.Runtime.InteropServices.CharSet.Unicode)]
public static extern System.IntPtr SendMessageTimeout(System.IntPtr window, uint message, System.IntPtr wParam, string lParam, uint flags, uint timeout, out System.IntPtr result);
'@
    $r = [IntPtr]::Zero
    # HWND_BROADCAST, WM_SETTINGCHANGE, SMTO_ABORTIFHUNG
    [void][Nerdium.Broadcast]::SendMessageTimeout([IntPtr]0xffff, 0x1A, [IntPtr]::Zero, 'ImmersiveColorSet', 2, 1000, [ref]$r)
}

function Get-WindowsBefore {
    $saved = [ordered]@{}
    foreach ($v in Get-WindowsValues @{ accent = '#000000'; light = $false }) { $saved["$($v.Key)|$($v.Name)"] = Get-RegistryText $v.Key $v.Name }
    return $saved
}

function Set-WindowsTheme($P, $Entry) {
    $written = [ordered]@{}
    foreach ($v in Get-WindowsValues $P) {
        $text = if ($v.Type -eq 'Binary') { 'Binary:' + [Convert]::ToBase64String($v.Value) } else { "DWord:$($v.Value)" }
        $written["$($v.Key)|$($v.Name)"] = $text
        Set-RegistryText $v.Key $v.Name $text
    }
    Send-ColorsChanged
    return $written
}

function Restore-WindowsTheme($Entry) {
    foreach ($item in $Entry.written.PSObject.Properties) {
        $key, $name = $item.Name -split '\|', 2
        if ((Get-RegistryText $key $name) -ceq $item.Value) { Set-RegistryText $key $name $Entry.before.($item.Name) }
    }
    Send-ColorsChanged
}

# ---------------------------------------------------------------- Windows Terminal

function Get-TerminalFiles {
    $found = @()
    $packages = Join-Path $env:LOCALAPPDATA 'Packages'
    foreach ($n in 'Microsoft.WindowsTerminal_8wekyb3d8bbwe', 'Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe') { $found += Join-Path $packages "$n\LocalState\settings.json" }
    $found += Join-Path $env:LOCALAPPDATA 'Microsoft\Windows Terminal\settings.json'
    return @($found | Where-Object { Test-Path -LiteralPath $_ })
}

$TerminalName = 'Nerdium'
$TerminalScheme = @('profiles', 'defaults', 'colorScheme')
$TerminalTheme = @('theme')

function Get-TerminalBefore {
    $saved = [ordered]@{}
    foreach ($f in Get-TerminalFiles) {
        $text = (Read-SettingsFile $f).Text
        $saved[$f] = [ordered]@{ scheme = Get-JsonRaw $text $TerminalScheme; theme = Get-JsonRaw $text $TerminalTheme }
    }
    return $saved
}

function Set-TerminalTheme($P, $Entry) {
    $scheme = [ordered]@{ name = $TerminalName; background = $P.background; foreground = $P.foreground; cursorColor = $P.cursor; selectionBackground = $P.selection }
    foreach ($n in 'black', 'red', 'green', 'yellow', 'blue', 'magenta', 'cyan', 'white') {
        $its = if ($n -eq 'magenta') { 'purple' } else { $n }
        $scheme[$its] = $P[$n]
        $scheme['bright' + $its.Substring(0, 1).ToUpperInvariant() + $its.Substring(1)] = $P["bright_$n"]
    }
    $theme = [ordered]@{
        name   = $TerminalName
        tab    = [ordered]@{ background = 'terminalBackground'; unfocusedBackground = "$($P.deep)ff" }
        tabRow = [ordered]@{ background = "$($P.deep)ff"; unfocusedBackground = "$($P.deep)ff" }
        window = [ordered]@{ applicationTheme = $(if ($P.light) { 'light' } else { 'dark' }) }
    }
    foreach ($f in Get-TerminalFiles) {
        $file = Read-SettingsFile $f
        $text = Set-JsonNamed $file.Text @('schemes') $TerminalName (ConvertTo-JsonLines $scheme)
        $text = Set-JsonNamed $text @('themes') $TerminalName (ConvertTo-JsonLines $theme)
        $text = Set-JsonRaw $text $TerminalScheme (ConvertTo-Json $TerminalName)
        $text = Set-JsonRaw $text $TerminalTheme (ConvertTo-Json $TerminalName)
        Write-SettingsFile $f $file $text
    }
    return $null
}

function Restore-TerminalTheme($Entry) {
    foreach ($item in $Entry.before.PSObject.Properties) {
        if (-not (Test-Path -LiteralPath $item.Name)) { continue }
        $file = Read-SettingsFile $item.Name
        $text = $file.Text
        foreach ($part in @($TerminalScheme, $item.Value.scheme), @($TerminalTheme, $item.Value.theme)) {
            if ((Get-JsonRaw $text $part[0]) -cne (ConvertTo-Json $TerminalName)) { continue }
            $text = if ($null -eq $part[1]) { Remove-JsonPath $text $part[0] } else { Set-JsonRaw $text $part[0] $part[1] }
        }
        $text = Set-JsonNamed $text @('schemes') $TerminalName ''
        $text = Set-JsonNamed $text @('themes') $TerminalName ''
        Write-SettingsFile $item.Name $file $text
    }
}

# ---------------------------------------------------------------- VS Code

function Get-VSCodeFiles {
    return @('Code', 'Code - Insiders', 'VSCodium' | ForEach-Object { Join-Path $env:APPDATA "$_\User" } |
             Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { Join-Path $_ 'settings.json' })
}

function Get-VSCodeColors($P) {
    $bg = $P.background; $deep = $P.deep; $up = $P.surface; $fg = $P.foreground; $muted = $P.muted; $accent = $P.accent; $on = $P.onAccent; $line = "$($P.muted)33"
    $c = [ordered]@{
        'foreground' = $fg; 'focusBorder' = $accent; 'descriptionForeground' = $muted; 'icon.foreground' = $fg; 'widget.border' = $line; 'selection.background' = $P.selection
        'textLink.foreground' = $accent; 'textLink.activeForeground' = $accent; 'progressBar.background' = $accent; 'errorForeground' = $P.red
        'editor.background' = $bg; 'editor.foreground' = $fg; 'editorCursor.foreground' = $P.cursor; 'editor.selectionBackground' = $P.selection; 'editor.lineHighlightBackground' = "$($up)88"
        'editorLineNumber.foreground' = "$($muted)aa"; 'editorLineNumber.activeForeground' = $accent; 'editorIndentGuide.background1' = $line; 'editorIndentGuide.activeBackground1' = $muted
        'editorWidget.background' = $deep; 'editorHoverWidget.background' = $deep; 'editorSuggestWidget.background' = $deep; 'editorSuggestWidget.selectedBackground' = $P.selection; 'editorSuggestWidget.highlightForeground' = $accent
        'editorGroup.border' = $line; 'editorGroupHeader.tabsBackground' = $deep; 'editorGutter.addedBackground' = $P.green; 'editorGutter.modifiedBackground' = $P.blue; 'editorGutter.deletedBackground' = $P.red
        'tab.activeBackground' = $bg; 'tab.activeForeground' = $fg; 'tab.activeBorderTop' = $accent; 'tab.inactiveBackground' = $deep; 'tab.inactiveForeground' = $muted; 'tab.border' = $deep; 'breadcrumb.background' = $bg
        'titleBar.activeBackground' = $deep; 'titleBar.activeForeground' = $fg; 'titleBar.inactiveBackground' = $deep; 'titleBar.inactiveForeground' = $muted; 'titleBar.border' = $line
        'activityBar.background' = $deep; 'activityBar.foreground' = $accent; 'activityBar.inactiveForeground' = $muted; 'activityBar.activeBorder' = $accent; 'activityBar.border' = $line; 'activityBarBadge.background' = $accent; 'activityBarBadge.foreground' = $on
        'sideBar.background' = $deep; 'sideBar.foreground' = $fg; 'sideBar.border' = $line; 'sideBarTitle.foreground' = $muted; 'sideBarSectionHeader.background' = $deep; 'sideBarSectionHeader.foreground' = $fg
        'statusBar.background' = $deep; 'statusBar.foreground' = $muted; 'statusBar.border' = $line; 'statusBar.noFolderBackground' = $deep; 'statusBar.debuggingBackground' = $accent; 'statusBar.debuggingForeground' = $on; 'statusBarItem.remoteBackground' = $accent; 'statusBarItem.remoteForeground' = $on
        'panel.background' = $deep; 'panel.border' = $line; 'panelTitle.activeForeground' = $fg; 'panelTitle.activeBorder' = $accent; 'panelTitle.inactiveForeground' = $muted
        'list.activeSelectionBackground' = $P.selection; 'list.activeSelectionForeground' = $fg; 'list.inactiveSelectionBackground' = $up; 'list.hoverBackground' = $up; 'list.highlightForeground' = $accent
        'button.background' = $accent; 'button.foreground' = $on; 'badge.background' = $accent; 'badge.foreground' = $on; 'checkbox.background' = $up
        'input.background' = $up; 'input.foreground' = $fg; 'input.border' = $line; 'input.placeholderForeground' = $muted; 'dropdown.background' = $up; 'dropdown.foreground' = $fg; 'dropdown.border' = $line
        'menu.background' = $deep; 'menu.foreground' = $fg; 'menu.selectionBackground' = $P.selection; 'quickInput.background' = $deep; 'quickInput.foreground' = $fg; 'notifications.background' = $deep; 'notifications.foreground' = $fg
        'terminal.background' = $deep; 'terminal.foreground' = $fg; 'terminalCursor.foreground' = $P.cursor
    }
    foreach ($n in 'black', 'red', 'green', 'yellow', 'blue', 'magenta', 'cyan', 'white') {
        $its = $n.Substring(0, 1).ToUpperInvariant() + $n.Substring(1)
        $c["terminal.ansi$its"] = $P[$n]
        $c["terminal.ansiBright$its"] = $P["bright_$n"]
    }
    return $c
}

function Get-VSCodeTokens($P) {
    return [ordered]@{ comments = $P.muted; strings = $P.green; keywords = $P.magenta; functions = $P.blue; types = $P.yellow; numbers = $P.bright_red; variables = $P.foreground }
}

$VSCodeParts = [ordered]@{ colors = 'workbench.colorCustomizations'; tokens = 'editor.tokenColorCustomizations' }

function Get-VSCodeBefore {
    $saved = [ordered]@{}
    foreach ($f in Get-VSCodeFiles) {
        if (-not (Test-Path -LiteralPath $f)) { $saved[$f] = [ordered]@{ file = $false; colors = $null; tokens = $null }; continue }
        $text = (Read-SettingsFile $f).Text
        $saved[$f] = [ordered]@{ file = $true; colors = Get-JsonRaw $text @($VSCodeParts.colors); tokens = Get-JsonRaw $text @($VSCodeParts.tokens) }
    }
    return $saved
}

# Takes out the colours written last time that are still as written.
function Remove-VSCodeColors([string]$Text, [string]$Part, $Written) {
    if (-not $Written) { return $Text }
    foreach ($c in $Written.PSObject.Properties) {
        if ((Get-JsonRaw $Text @($Part, $c.Name)) -ceq (ConvertTo-Json $c.Value)) { $Text = Remove-JsonPath $Text @($Part, $c.Name) }
    }
    return $Text
}

function Get-VSCodeWritten($Entry, [string]$File, [string]$Part) {
    if (-not $Entry -or -not $Entry.written) { return $null }
    $one = $Entry.written.PSObject.Properties[$File]
    if ($one) { return $one.Value.$Part }
    return $null
}

function Set-VSCodeTheme($P, $Entry) {
    $written = [ordered]@{}
    $wanted = @{ colors = Get-VSCodeColors $P; tokens = Get-VSCodeTokens $P }
    foreach ($f in Get-VSCodeFiles) {
        $file = if (Test-Path -LiteralPath $f) { Read-SettingsFile $f } else { @{ Text = ''; Bom = $false } }
        $text = if ($file.Text.Trim() -eq '') { "{`n}`n" } else { $file.Text }
        $written[$f] = [ordered]@{}
        foreach ($part in $VSCodeParts.Keys) {
            $setting = $VSCodeParts[$part]
            $text = Remove-VSCodeColors $text $setting (Get-VSCodeWritten $Entry $f $part)
            $node = Find-JsonNode $text @($setting)
            # Colours you have set yourself win over the theme's.
            $yours = @(if ($node) { $node.Items | ForEach-Object { $_.Key } })
            $add = [ordered]@{}
            foreach ($k in $wanted[$part].Keys) { if ($yours -cnotcontains $k) { $add[$k] = $wanted[$part][$k] } }
            $written[$f][$part] = $add
            if ($add.Count -eq 0) { continue }
            if (-not $node) { $text = Set-JsonRaw $text @($setting) (ConvertTo-JsonLines $add); continue }
            $lines = @($add.Keys | ForEach-Object { "$(ConvertTo-Json $_): $(ConvertTo-Json $add[$_])" })
            $text = Add-JsonEntry $text $node ($lines -join ",`n")
        }
        Write-SettingsFile $f $file $text
    }
    return $written
}

function Restore-VSCodeTheme($Entry) {
    foreach ($item in $Entry.before.PSObject.Properties) {
        if (-not (Test-Path -LiteralPath $item.Name)) { continue }
        $file = Read-SettingsFile $item.Name
        if ($file.Text.Trim() -eq '') { continue }
        $text = $file.Text
        foreach ($part in $VSCodeParts.Keys) {
            $setting = $VSCodeParts[$part]
            $text = Remove-VSCodeColors $text $setting (Get-VSCodeWritten $Entry $item.Name $part)
            $node = Find-JsonNode $text @($setting)
            if (-not $node -or $node.Items.Count -gt 0) { continue }
            # Empty now: as it was, which is either not there or empty too.
            $was = $item.Value.$part
            $text = if ($null -eq $was) { Remove-JsonPath $text @($setting) } elseif ($was -match '^\{\s*\}$') { Set-JsonRaw $text @($setting) $was } else { $text }
        }
        Write-SettingsFile $item.Name $file $text
    }
}

# ---------------------------------------------------------------- the switches

# The name in nerdium.json (apps.<name>), whether it is on without a setting, and its functions.
$AppTargets = @(
    @{ Name = 'windows'; Default = $true; Title = 'Windows colours'; Before = { Get-WindowsBefore }; Set = { param($p, $e) Set-WindowsTheme $p $e }; Restore = { param($e) Restore-WindowsTheme $e } }
    @{ Name = 'terminal'; Default = $true; Title = 'Windows Terminal'; Before = { Get-TerminalBefore }; Set = { param($p, $e) Set-TerminalTheme $p $e }; Restore = { param($e) Restore-TerminalTheme $e } }
    @{ Name = 'vscode'; Default = $false; Title = 'VS Code'; Before = { Get-VSCodeBefore }; Set = { param($p, $e) Set-VSCodeTheme $p $e }; Restore = { param($e) Restore-VSCodeTheme $e } }
)

function Get-AppSwitch($Target) {
    $file = Join-Path $ConfigHome 'nerdium.json'
    if (-not (Test-Path -LiteralPath $file)) { return $Target.Default }
    $data = [IO.File]::ReadAllText($file) | ConvertFrom-Json
    $apps = if ($data) { $data.PSObject.Properties['apps'] } else { $null }
    $one = if ($apps -and $apps.Value) { $apps.Value.PSObject.Properties[$Target.Name] } else { $null }
    if ($one -and $one.Value -is [bool]) { return $one.Value }
    return $Target.Default
}

function Read-AppsState {
    if (-not (Test-Path -LiteralPath $AppsStateFile)) { return [pscustomobject]@{} }
    return ([IO.File]::ReadAllText($AppsStateFile) | ConvertFrom-Json)
}

function Save-AppsState($State) { Write-Utf8 $AppsStateFile ($State | ConvertTo-Json -Depth 8) }

function Invoke-Apps([string]$Verb) {
    if ($Verb -notin 'sync', 'restore', 'status') { throw 'waku-theme apps sync | restore | status' }
    # Two at once (a theme change on the heels of a switch) would save each other's colours.
    $lock = New-Object Threading.Mutex($false, 'NerdiumAppThemes')
    try { [void]$lock.WaitOne(30000) } catch [Threading.AbandonedMutexException] { }
    $failed = 0
    try {
        $state = Read-AppsState
        if ($Verb -eq 'status') {
            foreach ($t in $AppTargets) {
                $entry = $state.PSObject.Properties[$t.Name]
                '{0,-18} {1,-4} {2}' -f $t.Title, $(if (Get-AppSwitch $t) { 'on' } else { 'off' }), $(if ($entry) { "themed: $(($entry.Value.applied | ConvertFrom-Json).name)" } else { 'not themed' })
            }
            return
        }
        $theme = Get-CurrentTheme
        $palette = if ($Verb -eq 'sync' -and $theme) { Get-AppPalette $theme } else { $null }
        $signature = if ($palette) { $palette | ConvertTo-Json -Compress } else { '' }
        foreach ($t in $AppTargets) {
            $property = $state.PSObject.Properties[$t.Name]
            $entry = if ($property) { $property.Value } else { $null }
            try {
                if ($Verb -eq 'sync' -and (Get-AppSwitch $t)) {
                    if (-not $palette -or ($entry -and $entry.applied -ceq $signature)) { continue }
                    if (-not $entry) {
                        # Saved before anything is written.
                        $entry = [pscustomobject]@{ before = & $t.Before; written = $null; applied = '{"name":"?"}' }
                        $state | Add-Member -NotePropertyName $t.Name -NotePropertyValue $entry -Force
                        Save-AppsState $state
                        $state = Read-AppsState
                        $entry = $state.($t.Name)
                    }
                    $entry.written = & $t.Set $palette $entry
                    $entry.applied = $signature
                    Save-AppsState $state
                    Write-Host "$($t.Title): $theme"
                } elseif ($entry) {
                    & $t.Restore $entry
                    $state.PSObject.Properties.Remove($t.Name)
                    Save-AppsState $state
                    Write-Host "$($t.Title): as before"
                }
            } catch {
                # One program's broken settings file does not keep the others from their colours.
                $failed++
                Write-Warning "$($t.Title): $($_.Exception.Message)"
            }
        }
    } finally {
        $lock.ReleaseMutex()
        $lock.Dispose()
    }
    if ($failed) { exit 1 }
}
