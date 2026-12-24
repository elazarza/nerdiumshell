<#
.SYNOPSIS
    Install and switch Omarchy themes for waku.

.DESCRIPTION
    waku-theme reads Omarchy 4 themes (colors.toml, shell.*.toml, backgrounds\) and Omarchy 3
    themes (alacritty.toml), turns them into waku's theme.qml and sets the theme's wallpaper.
    Your shell.qml (the bar layout) is never touched: a theme changes the look, not the layout.

    Themes live in <config home>\themes\<name>, the active one is named in themes\.current.
    The config home is $env:WAKU_CONFIG_HOME, else %USERPROFILE%\.config\waku, as for waku.

    A theme can ship its own waku look: waku\theme.qml in the theme is used as is.
    Your own tweaks go in <config home>\theme.overrides.toml (ThemeSpec keys, e.g.
    fontFamily = "Cascadia Code"); they are applied on top of every theme.

    Nerdium ships a theme library (themes\sources.json): "waku-theme catalog" lists it and
    "waku-theme install <name>" installs a theme from it by name. A name that is not in it is
    looked up in Omarchy's catalogue (https://themes.omarchy.org), as is "omarchy:<name>".

.EXAMPLE
    waku-theme catalog
    waku-theme install hermarchy
    waku-theme install https://github.com/devSviat/omarchy-abstract-black-theme
    waku-theme install devSviat/omarchy-abstract-black-theme -NoSet
    waku-theme set abstract-black
    waku-theme list
    waku-theme wallpaper next
    waku-theme update
    waku-theme fonts      # JetBrainsMono Nerd Font: Omarchy's font and waku's icon fallback
    waku-theme apps       # what of the theme is in Windows and other programs (sync, restore)
    waku-theme new my-theme      # start a theme from the template, in .\my-theme
    waku-theme search tokyo      # community themes on GitHub (topics nerdium-theme, omarchy-theme)
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('install', 'set', 'list', 'catalog', 'marketplace', 'search', 'new', 'current', 'update', 'remove', 'wallpaper', 'rotate', 'font', 'apply', 'fonts', 'apps', 'help')]
    [string]$Command = 'help',

    [Parameter(Position = 1)]
    [string]$Target,

    # wallpaper set|add|remove: the files.
    [Parameter(Position = 2, ValueFromRemainingArguments = $true)]
    [string[]]$Rest,

    # install: download only, do not switch to the theme.
    [switch]$NoSet,
    # set/apply: keep the current wallpaper.
    [switch]$NoWallpaper,
    # list, catalog, marketplace, wallpaper list: machine-readable output (the Nerdium menu reads it).
    [switch]$Json,
    # rotate: only when the last rotation is at least -Minutes old.
    [switch]$IfDue,
    [double]$Minutes = 30,
    # rotate: a different wallpaper on each screen.
    [switch]$PerMonitor,
    # rotate: in name order instead of a shuffled playlist.
    [switch]$NoShuffle,
    # rotate: a folder of your own (recursive) instead of the theme's backgrounds.
    [string]$Folder = '',
    # rotate: animated backgrounds (GIFs, videos): off, mixed (each screen with -Chance) or always.
    [ValidateSet('off', 'mixed', 'always')]
    [string]$AnimatedMode = 'off',
    [double]$Chance = 0.34,
    [switch]$NoGifs,
    [switch]$NoVideos,
    # rotate -Folder: only animated files under folders of these names (comma separated; empty:
    # from anywhere).
    [string]$AnimatedFolders = 'animated',
    # rotate: only these screens (1-based, left to right, comma separated; empty: all) ...
    [string]$Screens = '',
    # ... or just this one.
    [int]$Screen = 0,
    # rotate: back to the wallpapers before the last rotation.
    [switch]$Previous,
    # rotate: say what each screen has now, change nothing.
    [switch]$Show
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 3

# ---------------------------------------------------------------- paths

function Get-ConfigHome {
    if ($env:WAKU_CONFIG_HOME) { return $env:WAKU_CONFIG_HOME }
    return (Join-Path $env:USERPROFILE '.config\waku')
}

$ConfigHome = Get-ConfigHome
$ThemesDir = Join-Path $ConfigHome 'themes'
$CurrentFile = Join-Path $ThemesDir '.current'
$StateFile = Join-Path $ThemesDir '.wallpaper'

function Write-Utf8([string]$Path, [string]$Text) {
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    [IO.File]::WriteAllText($Path, $Text, (New-Object Text.UTF8Encoding($false)))
}

function Get-CurrentTheme {
    if (Test-Path $CurrentFile) { return ([IO.File]::ReadAllText($CurrentFile)).Trim() }
    return $null
}

function Get-ThemeDir([string]$Name) {
    if (-not $Name) { throw 'Name a theme. "waku-theme list" shows the installed ones.' }
    $dir = Join-Path $ThemesDir $Name
    if (-not (Test-Path $dir)) { throw "Theme '$Name' is not installed. Installed: $((Get-ThemeNames) -join ', ')" }
    return $dir
}

function Get-ThemeNames {
    if (-not (Test-Path $ThemesDir)) { return @() }
    return @(Get-ChildItem $ThemesDir -Directory | Where-Object { -not $_.Name.StartsWith('.') } |
             Select-Object -ExpandProperty Name | Sort-Object)
}

# omarchy-abstract-black-theme -> abstract-black (the name Omarchy gives it).
function ConvertTo-ThemeName([string]$Source) {
    $leaf = ($Source.TrimEnd('/', '\') -split '[/\\]')[-1]
    $leaf = $leaf -replace '\.git$', ''
    $leaf = $leaf -replace '^omarchy-', '' -replace '-theme$', ''
    return $leaf.ToLowerInvariant()
}

# ---------------------------------------------------------------- TOML (the flat subset themes use)

# Returns a hashtable of "section.key" (or "key") -> string / double / bool.
function Read-Toml([string]$Path) {
    $table = @{}
    if (-not (Test-Path $Path)) { return $table }
    $section = ''
    foreach ($raw in [IO.File]::ReadAllLines($Path)) {
        $line = $raw.Trim()
        if ($line -eq '' -or $line.StartsWith('#')) { continue }
        if ($line -match '^\[\[?\s*([^\]]+?)\s*\]\]?$') { $section = $Matches[1].Trim('"'); continue }
        if ($line -notmatch '^\s*("?)([^"=]+?)\1\s*=\s*(.+)$') { continue }
        $key = $Matches[2].Trim()
        $rest = $Matches[3].Trim()
        if ($rest -match '^"((?:[^"\\]|\\.)*)"') { $value = $Matches[1] }
        elseif ($rest -match "^'([^']*)'") { $value = $Matches[1] }
        else {
            $rest = ($rest -replace '\s+#.*$', '').Trim()
            if ($rest -eq 'true') { $value = $true }
            elseif ($rest -eq 'false') { $value = $false }
            elseif ($rest -match '^[+-]?\d+(\.\d+)?$') { $value = [double]::Parse($rest, [Globalization.CultureInfo]::InvariantCulture) }
            else { $value = $rest }
        }
        $full = if ($section) { "$section.$key" } else { $key }
        $table[$full] = $value
    }
    return $table
}

function Get-Value($Table, [string[]]$Keys, $Default = $null) {
    foreach ($k in $Keys) { if ($Table.ContainsKey($k) -and $null -ne $Table[$k] -and "$($Table[$k])" -ne '') { return $Table[$k] } }
    return $Default
}

# ---------------------------------------------------------------- colours

# Any of #rgb, #rrggbb, #rrggbbaa, 0xrrggbb, rgb(rrggbb), rgba(rrggbbaa) -> @{ R; G; B; A } (0-255).
function ConvertFrom-Color([string]$Text) {
    if (-not $Text) { return $null }
    $t = $Text.Trim()
    if ($t -match 'rgba?\(\s*([0-9a-fA-F]{6,8})\s*\)') { $t = $Matches[1] }
    elseif ($t -match 'rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([\d.]+)\s*)?\)') {
        $a = if ($Matches[4]) { [int]([double]::Parse($Matches[4], [Globalization.CultureInfo]::InvariantCulture) * 255) } else { 255 }
        return @{ R = [int]$Matches[1]; G = [int]$Matches[2]; B = [int]$Matches[3]; A = $a }
    }
    $t = $t -replace '^#', '' -replace '^0x', ''
    if ($t -match '^[0-9a-fA-F]{3}$') { $t = -join ($t.ToCharArray() | ForEach-Object { "$_$_" }) }
    if ($t -notmatch '^[0-9a-fA-F]{6}([0-9a-fA-F]{2})?$') { return $null }
    $c = @{
        R = [Convert]::ToInt32($t.Substring(0, 2), 16)
        G = [Convert]::ToInt32($t.Substring(2, 2), 16)
        B = [Convert]::ToInt32($t.Substring(4, 2), 16)
        A = 255
    }
    if ($t.Length -eq 8) { $c.A = [Convert]::ToInt32($t.Substring(6, 2), 16) }
    return $c
}

# QML colour string: #rrggbb when opaque, else #aarrggbb. $Alpha (0-1) multiplies the colour's own.
function Format-Color($Color, [double]$Alpha = 1.0) {
    if ($null -eq $Color) { return $null }
    if ($Color -is [string]) { $Color = ConvertFrom-Color $Color; if ($null -eq $Color) { return $null } }
    # [double] literals: with an int 1, PowerShell picks Math.Min(int, int) and rounds 0.12 to 0.
    $a = [int][Math]::Round($Color.A * [Math]::Max([double]0, [Math]::Min([double]1, [double]$Alpha)))
    $rgb = '{0:x2}{1:x2}{2:x2}' -f $Color.R, $Color.G, $Color.B
    if ($a -ge 255) { return "#$rgb" }
    return ('#{0:x2}{1}' -f $a, $rgb)
}

# The first colour of a gradient such as "rgba(d7e4f866) rgba(8fb4de2e) 90deg".
function Get-FirstColor([string]$Text) {
    if (-not $Text) { return $null }
    if ($Text -match '(rgba?\([^)]*\)|#[0-9a-fA-F]{3,8}|0x[0-9a-fA-F]{6,8})') { return ConvertFrom-Color $Matches[1] }
    return $null
}

# ---------------------------------------------------------------- reading a theme

function Get-Palette([string]$Dir) {
    $colors = Read-Toml (Join-Path $Dir 'colors.toml')
    if ($colors.Count -gt 0) {
        return @{
            Source       = 'colors.toml'
            Mode         = Get-Value $colors @('mode') 'dark'
            Foreground   = Get-Value $colors @('foreground')
            Background   = Get-Value $colors @('background')
            Lighter      = Get-Value $colors @('lighter_background', 'background')
            Accent       = Get-Value $colors @('accent', 'blue', 'cursor')
            Selection    = Get-Value $colors @('selection', 'selection_background', 'lighter_background')
            Muted        = Get-Value $colors @('muted', 'dark_foreground', 'bright_black', 'color8')
            Red          = Get-Value $colors @('red', 'color1') '#e5484d'
            Green        = Get-Value $colors @('green', 'color2') '#38c172'
            Yellow       = Get-Value $colors @('yellow', 'color3') '#f0c36d'
            ActiveBorder = Get-Value $colors @('hyprland_active_border', 'active_border_color')
        }
    }
    # Omarchy 3: no colors.toml, but every theme has a terminal palette.
    $al = Read-Toml (Join-Path $Dir 'alacritty.toml')
    if ($al.Count -gt 0) {
        $bg = Get-Value $al @('colors.primary.background') '#1e1e2e'
        return @{
            Source       = 'alacritty.toml'
            Mode         = 'dark'
            Foreground   = Get-Value $al @('colors.primary.foreground') '#cdd6f4'
            Background   = $bg
            Lighter      = Get-Value $al @('colors.normal.black', 'colors.selection.background') $bg
            Accent       = Get-Value $al @('colors.normal.blue', 'colors.cursor.cursor') '#89b4fa'
            Selection    = Get-Value $al @('colors.selection.background', 'colors.normal.black') $bg
            Muted        = Get-Value $al @('colors.bright.black') '#6c7086'
            Red          = Get-Value $al @('colors.normal.red') '#f38ba8'
            Green        = Get-Value $al @('colors.normal.green') '#a6e3a1'
            Yellow       = Get-Value $al @('colors.normal.yellow') '#f9e2af'
            ActiveBorder = $null
        }
    }
    throw "No colors.toml or alacritty.toml in ${Dir}: not an Omarchy theme."
}

# A shell.*.toml border: a colour, or a reference to the Hyprland border / the foreground.
function Resolve-Border([string]$Spec, $Palette) {
    if (-not $Spec) { return $null }
    switch -Regex ($Spec) {
        'foreground' { return ConvertFrom-Color $Palette.Foreground }
        'active-border' { $c = Get-FirstColor $Palette.ActiveBorder; if ($c) { $c.A = 255; return $c }; return ConvertFrom-Color $Palette.Accent }
        default { return ConvertFrom-Color $Spec }
    }
}

function Get-InstalledFonts {
    Add-Type -AssemblyName System.Drawing
    return @((New-Object System.Drawing.Text.InstalledFontCollection).Families | ForEach-Object Name)
}

# ---------------------------------------------------------------- theme.qml

function New-ThemeQml([string]$Name, [string]$Dir) {
    $p = Get-Palette $Dir
    $bar = Read-Toml (Join-Path $Dir 'shell.bar.toml')
    $popups = Read-Toml (Join-Path $Dir 'shell.popups.toml')
    $menu = Read-Toml (Join-Path $Dir 'shell.menu.toml')

    $fg = ConvertFrom-Color $p.Foreground
    $accent = ConvertFrom-Color $p.Accent

    $barBg = Get-Value $bar @('background') $p.Lighter
    $barAlpha = [double](Get-Value $bar @('background-alpha') 0.85)
    $barText = Get-Value $bar @('text') $p.Foreground
    $size = [int](Get-Value $bar @('size-horizontal') 26)

    $popBg = Get-Value $popups @('background') $p.Background
    $popAlpha = [double](Get-Value $popups @('background-alpha') 0.94)
    $popBorder = Resolve-Border (Get-Value $popups @('border') 'hyprland.active-border') $p
    $popBorderAlpha = [double](Get-Value $popups @('border-alpha') 0.6)

    $selBg = Get-Value $menu @('selected-background') $p.Accent
    $selAlpha = [double](Get-Value $menu @('selected-background-alpha') 0.3)

    $fonts = Get-InstalledFonts
    $font = @('JetBrainsMono Nerd Font', 'JetBrainsMono NF', 'JetBrains Mono', 'Cascadia Mono', 'Consolas') |
            Where-Object { $fonts -contains $_ } | Select-Object -First 1
    $iconFallback = @('JetBrainsMono NFP', 'JetBrainsMono Nerd Font Propo', 'JetBrainsMono Nerd Font', 'Symbols Nerd Font') |
                    Where-Object { $fonts -contains $_ } | Select-Object -First 1

    $props = [ordered]@{
        text          = Format-Color $barText
        surface       = Format-Color $barBg $barAlpha
        accent        = Format-Color $accent
        onAccent      = Format-Color $p.Background
        warn          = Format-Color $p.Red
        good          = Format-Color $p.Green
        caution       = Format-Color $p.Yellow
        # Omarchy bars are flat: widgets sit on the bar, a hover lights them.
        barFill       = '#00000000'
        barFillHover  = Format-Color $fg 0.12
        fill          = Format-Color $fg 0.10
        fillHover     = Format-Color $fg 0.20
        fillActive    = Format-Color $selBg $selAlpha
        fillUsed      = Format-Color $fg 0.15
        fillEmpty     = Format-Color $fg 0.07
        popupSurface  = Format-Color $popBg $popAlpha
        popupBorder   = if ($popBorder) { Format-Color $popBorder $popBorderAlpha } else { Format-Color $fg 0.2 }
        popupRadius   = 12
        fontFamily    = $font
        iconFontFallback = $iconFallback
        fontSize      = 13
        smallFontSize = 12
        pillHeight    = [Math]::Max(22, [Math]::Min(34, $size))
        radius        = 8
        padding       = 10
        spacing       = 6
    }

    # Your tweaks win over every theme.
    $overrides = Read-Toml (Join-Path $ConfigHome 'theme.overrides.toml')
    foreach ($k in $overrides.Keys) { $props[$k] = $overrides[$k] }

    $lines = foreach ($k in $props.Keys) {
        $v = $props[$k]
        if ($null -eq $v -or "$v" -eq '') { continue }
        if ($v -is [bool]) { "    ${k}: $("$v".ToLowerInvariant())" }
        elseif ($v -is [int] -or $v -is [double]) { "    ${k}: $([string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0}', $v))" }
        else { "    ${k}: `"$v`"" }
    }

    return @"
// Generated by waku-theme from the '$Name' theme ($($p.Source)). Do not edit: it is rewritten on
// every "waku-theme set". Put your own tweaks in theme.overrides.toml beside this file.
import waku

ThemeSpec {
$($lines -join "`n")
}
"@
}

# ---------------------------------------------------------------- wallpaper

# Your own extra wallpapers for a theme live beside the config, so updating or reinstalling the
# theme keeps them: <config home>\backgrounds\<theme>.
function Get-ExtrasDir([string]$Theme) { return (Join-Path (Join-Path $ConfigHome 'backgrounds') $Theme) }

# The theme's wallpapers, then your extras, each in name order.
function Get-Wallpapers([string]$Dir) {
    $out = @()
    foreach ($bg in @((Join-Path $Dir 'backgrounds'), (Get-ExtrasDir (Split-Path -Leaf $Dir)))) {
        if (-not (Test-Path $bg)) { continue }
        $out += @(Get-ChildItem $bg -File | Where-Object { $_.Extension -match '^\.(png|jpe?g|bmp|webp)$' } |
                  Sort-Object Name | Select-Object -ExpandProperty FullName)
    }
    return $out
}

function Test-WakuRunning { return [bool](Get-Process nerdium, waku -ErrorAction SilentlyContinue) }

# The control client (nerdiumctl.exe in Nerdium, wakuc.exe in the engine) for this config home. Its
# stderr ("no bar is running") is not fatal; the exit code tells.
function Invoke-Wakuc([string[]]$WakucArgs) {
    $exe = 'wakuc'
    if ($env:NERDIUM_HOME) {
        foreach ($name in 'nerdiumctl.exe', 'wakuc.exe') {
            $p = Join-Path $env:NERDIUM_HOME $name
            if (Test-Path $p) { $exe = $p; break }
        }
    }
    $saved = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { & $exe --config-home $ConfigHome @WakucArgs 2>&1 | Out-Null; return $LASTEXITCODE }
    catch { return 1 }
    finally { $ErrorActionPreference = $saved }
}

# Always through Windows itself: the engine's `wakuc wallpaper set` reports success for a path
# outside its wallpaper folder without changing the wallpaper.
function Set-Wallpaper([string]$Path) {
    if (-not ('WakuThemeWallpaper' -as [type])) {
        Add-Type -TypeDefinition 'using System.Runtime.InteropServices; public static class WakuThemeWallpaper { [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)] public static extern bool SystemParametersInfo(int a, int b, string c, int d); }'
    }
    Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name WallpaperStyle -Value 10
    Set-ItemProperty 'HKCU:\Control Panel\Desktop' -Name TileWallpaper -Value 0
    if (-not [WakuThemeWallpaper]::SystemParametersInfo(20, 0, $Path, 3)) { throw "Windows refused the wallpaper $Path" }
    Write-Utf8 $StateFile $Path
    Clear-PinnedAnimated
}

# ---------------------------------------------------------------- animated backgrounds
#
# A theme's animated backgrounds (GIFs, videos) live in backgrounds\animated\, the folder the
# rotation's animated mode looks in, with a still of the same name beside each one as its poster
# (the picker's thumbnail). Picking one pins it: the shell plays it on every screen even while the
# rotation's animated mode is off, until a still is picked or a rotation runs.

$AnimatedExt = '^\.(gif|mp4|m4v|mov|wmv|avi|mkv|webm)$'

function Get-AnimatedWallpapers([string]$Dir) {
    $out = @()
    foreach ($bg in @((Join-Path (Join-Path $Dir 'backgrounds') 'animated'), (Join-Path (Get-ExtrasDir (Split-Path -Leaf $Dir)) 'animated'))) {
        if (-not (Test-Path $bg)) { continue }
        foreach ($f in @(Get-ChildItem $bg -File | Where-Object { $_.Extension -match $AnimatedExt } | Sort-Object Name)) {
            $poster = @('.jpg', '.jpeg', '.png', '.webp') | ForEach-Object { Join-Path $f.DirectoryName ($f.BaseName + $_) } |
                      Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
            $out += [pscustomobject]@{ path = $f.FullName; poster = $(if ($poster) { $poster } else { '' }) }
        }
    }
    return $out
}

# The animated background pinned on every screen, or '' (the rotation state's `live` entries).
function Get-PinnedAnimated {
    if (-not (Test-Path $RotateFile)) { return '' }
    try { $state = Get-Content -Raw -Encoding UTF8 $RotateFile | ConvertFrom-Json } catch { return '' }
    foreach ($e in @(Get-StateValue $state 'live' @())) {
        if ($e -and (Get-StateValue $e 'pinned' $false) -and (Get-StateValue $e 'animated' '')) { return [string]$e.animated }
    }
    return ''
}

function Set-AnimatedWallpaper([string]$Path) {
    $state = if (Test-Path $RotateFile) { try { Get-Content -Raw -Encoding UTF8 $RotateFile | ConvertFrom-Json } catch { $null } } else { $null }
    if (-not $state) { $state = [pscustomobject]@{} }
    $old = @(Get-StateValue $state 'live' @())
    $still = if (Test-Path $StateFile) { ([IO.File]::ReadAllText($StateFile)).Trim() } else { '' }
    $screens = Get-RotateScreens
    $live = @(for ($i = 0; $i -lt $screens.Count; ++$i) {
            $s = if ($i -lt $old.Count -and $old[$i] -and (Get-StateValue $old[$i] 'still' '')) { $old[$i].still } else { $still }
            [pscustomobject]@{ still = $s; animated = $Path; pinned = $true }
        })
    $state | Add-Member -Force -NotePropertyName live -NotePropertyValue $live
    Write-Utf8 $RotateFile (($state | ConvertTo-Json -Depth 6) + "`n")
}

# A still picked by hand ends a pinned animated background.
function Clear-PinnedAnimated {
    if (-not (Test-Path $RotateFile)) { return }
    try { $state = Get-Content -Raw -Encoding UTF8 $RotateFile | ConvertFrom-Json } catch { return }
    $changed = $false
    foreach ($e in @(Get-StateValue $state 'live' @())) {
        if ($e -and (Get-StateValue $e 'pinned' $false)) {
            $e | Add-Member -Force -NotePropertyName animated -NotePropertyValue ''
            $e.pinned = $false
            $changed = $true
        }
    }
    if ($changed) { Write-Utf8 $RotateFile (($state | ConvertTo-Json -Depth 6) + "`n") }
}

# ---------------------------------------------------------------- fonts

# JetBrainsMono Nerd Font is Omarchy's font, and waku draws the Wi-Fi, Ethernet and VPN glyphs with
# its proportional variant (Theme.iconFontFallback = "JetBrainsMono NFP"): without it the Wifi
# widget shows no icon. The release is pinned and checked, and only the four files waku uses are
# installed, for the current user (no admin).
$NerdFontsVersion = 'v3.5.1'
$NerdFontsSha256 = '04d5e8f903693f9dd13e16f867e994834e681eb3c72c0d337a770dcda09010cf'
$NerdFontFiles = @(
    'JetBrainsMonoNerdFont-Regular.ttf',
    'JetBrainsMonoNerdFont-Bold.ttf',
    'JetBrainsMonoNerdFontPropo-Regular.ttf',
    'JetBrainsMonoNerdFontPropo-Bold.ttf'
)

function Test-NerdFont {
    $fonts = Get-InstalledFonts
    return ($fonts -contains 'JetBrainsMono NFP') -or ($fonts -contains 'JetBrainsMono Nerd Font Propo')
}

function Install-NerdFont {
    if (Test-NerdFont) { Write-Host 'JetBrainsMono Nerd Font is already installed.'; return }
    $url = "https://github.com/ryanoasis/nerd-fonts/releases/download/$NerdFontsVersion/JetBrainsMono.tar.xz"
    $work = Join-Path ([IO.Path]::GetTempPath()) ("waku-fonts-" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $work | Out-Null
    try {
        $archive = Join-Path $work 'JetBrainsMono.tar.xz'
        Write-Host "Downloading JetBrainsMono Nerd Font $NerdFontsVersion (7 MB)..."
        $ProgressPreference = 'SilentlyContinue'
        Invoke-WebRequest -Uri $url -OutFile $archive -UseBasicParsing
        $hash = (Get-FileHash -Algorithm SHA256 $archive).Hash.ToLowerInvariant()
        if ($hash -ne $NerdFontsSha256) { throw "Checksum mismatch for $url (got $hash)" }

        # Windows' own bsdtar (reads .tar.xz); a Git or MSYS tar earlier on PATH takes "C:" for a host.
        $tar = Join-Path $env:SystemRoot 'System32\tar.exe'
        & $tar -xf $archive -C $work @NerdFontFiles
        if ($LASTEXITCODE -ne 0) { throw 'Could not unpack the font archive.' }

        $fontDir = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Fonts'
        New-Item -ItemType Directory -Force $fontDir | Out-Null
        $reg = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
        if (-not (Test-Path $reg)) { New-Item -Force $reg | Out-Null }
        if (-not ('WakuThemeFonts' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class WakuThemeFonts {
    [DllImport("gdi32.dll", CharSet = CharSet.Unicode)] public static extern int AddFontResourceW(string file);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessageTimeoutW(IntPtr hWnd, uint msg, IntPtr w, IntPtr l, uint flags, uint timeout, out IntPtr result);
}
'@
        }
        foreach ($file in $NerdFontFiles) {
            $target = Join-Path $fontDir $file
            Copy-Item -Force -LiteralPath (Join-Path $work $file) -Destination $target
            $name = ([IO.Path]::GetFileNameWithoutExtension($file) -creplace '([a-z])([A-Z])', '$1 $2') + ' (TrueType)'
            Set-ItemProperty -Path $reg -Name $name -Value $target
            [WakuThemeFonts]::AddFontResourceW($target) | Out-Null
        }
        # Tell running programs (waku among them) that the font list changed.
        $out = [IntPtr]::Zero
        [WakuThemeFonts]::SendMessageTimeoutW([IntPtr]0xffff, 0x001D, [IntPtr]::Zero, [IntPtr]::Zero, 2, 1000, [ref]$out) | Out-Null
        Write-Host "Installed JetBrainsMono Nerd Font in $fontDir"
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# ---------------------------------------------------------------- commands

function Invoke-Apply([string]$Name) {
    $dir = Get-ThemeDir $Name
    $own = Join-Path $dir 'waku\theme.qml'
    $qml = if (Test-Path $own) { [IO.File]::ReadAllText($own) } else { New-ThemeQml $Name $dir }
    Write-Utf8 (Join-Path $ConfigHome 'theme.qml') $qml
    Write-Utf8 $CurrentFile $Name

    if (-not $NoWallpaper) {
        $walls = Get-Wallpapers $dir
        if ($walls.Count -gt 0) { Set-Wallpaper $walls[0]; Write-Host "Wallpaper: $(Split-Path -Leaf $walls[0])" }
    }
    if (Test-WakuRunning) { Invoke-Wakuc @('reload') | Out-Null }
    Write-Host "Theme '$Name' is active."
}

# ---------------------------------------------------------------- the Nerdium theme library

# themes/ beside the install (bin\..\themes) or in a checkout (tools\theme\..\..\themes), or
# $env:NERDIUM_HOME\themes. Holds sources.json, bundled\ and config-only\.
function Get-LibraryDir {
    $candidates = @()
    if ($env:NERDIUM_HOME) { $candidates += (Join-Path $env:NERDIUM_HOME 'themes') }
    $candidates += (Join-Path (Split-Path -Parent $PSScriptRoot) 'themes')
    $candidates += (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'themes')
    foreach ($c in $candidates) { if (Test-Path (Join-Path $c 'sources.json')) { return $c } }
    return $null
}

function Get-Library {
    $dir = Get-LibraryDir
    if (-not $dir) { return @() }
    return @((Get-Content -Raw -Encoding UTF8 (Join-Path $dir 'sources.json') | ConvertFrom-Json).themes)
}

function Save-Download([string]$Url, [string]$Path) {
    $ProgressPreference = 'SilentlyContinue'
    New-Item -ItemType Directory -Force (Split-Path -Parent $Path) | Out-Null
    Invoke-WebRequest -UseBasicParsing -Uri $Url -OutFile $Path
}

# A library theme by name: bundled themes are copied, config-only themes get their wallpapers from
# the author's repository at the pinned commit, catalog themes are downloaded from the author whole.
function Install-FromLibrary($Entry, [string]$Dest) {
    $lib = Get-LibraryDir
    switch ($Entry.tier) {
        { $_ -in 'bundled', 'nerdium' } {
            Copy-Item -Recurse (Join-Path (Join-Path $lib $Entry.tier) $Entry.name) $Dest
        }
        'config-only' {
            $src = Join-Path (Join-Path $lib 'config-only') $Entry.name
            Copy-Item -Recurse $src $Dest
            $meta = Get-Content -Raw -Encoding UTF8 (Join-Path $src 'theme.json') | ConvertFrom-Json
            foreach ($rel in @($meta.remoteBackgrounds)) {
                if (-not $rel) { continue }
                $url = "https://raw.githubusercontent.com/$($Entry.repo)/$($Entry.commit)/" + (($rel -split '/' | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/')
                Write-Host "  wallpaper from $($Entry.repo): $rel"
                Save-Download $url (Join-Path $Dest ($rel.Replace('/', '\')))
            }
        }
        'catalog' {
            Write-Host "Downloading $($Entry.title) from https://github.com/$($Entry.repo) (the author's repository; no licence is stated, so it is for your own use)."
            $work = Join-Path ([IO.Path]::GetTempPath()) ("nerdium-theme-" + [Guid]::NewGuid().ToString('N'))
            New-Item -ItemType Directory -Force $work | Out-Null
            try {
                $archive = Join-Path $work 'src.tar.gz'
                Save-Download "https://codeload.github.com/$($Entry.repo)/tar.gz/$($Entry.commit)" $archive
                & (Join-Path $env:SystemRoot 'System32\tar.exe') -xzf $archive -C $work
                if ($LASTEXITCODE -ne 0) { throw "Could not unpack $($Entry.repo)" }
                $top = Get-ChildItem -LiteralPath $work -Directory | Select-Object -First 1
                Move-Item -LiteralPath $top.FullName -Destination $Dest
            } finally {
                Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
            }
        }
        default { throw "Unknown tier '$($Entry.tier)' for $($Entry.name)" }
    }
}

# What the menu's Install Theme cards show for each library theme.
function Get-CatalogCards {
    # Previews that 0.4.16 downloaded all at once.
    Remove-Item -LiteralPath (Join-Path $env:LOCALAPPDATA 'Nerdium\cache\previews') -Recurse -Force -ErrorAction SilentlyContinue
    $installed = Get-ThemeNames
    $lib = Get-LibraryDir
    foreach ($t in Get-Library) {
        $dir = Join-Path (Join-Path $lib $t.tier) $t.name
        $preview = ''
        $wallpaper = ''
        $p = $null
        if (Test-Path $dir) {
            $own = Join-Path $dir 'preview.jpg'
            if (Test-Path $own) { $preview = $own }
            $walls = @(Get-Wallpapers $dir)
            if ($walls.Count) { $wallpaper = $walls[0] }
            $p = try { Get-Palette $dir } catch { $null }
        }
        # Not shipped whole: the author's picture, which the menu loads when its card is on screen.
        $prop = $t.PSObject.Properties['preview']
        if (-not $preview -and $prop -and $prop.Value) { $preview = "https://raw.githubusercontent.com/$($t.repo)/$($t.commit)/$($prop.Value)" }
        [ordered]@{
            name       = $t.name
            title      = $t.title
            tier       = $t.tier
            repo       = $t.repo
            stars      = $t.stars
            installed  = ($installed -contains $t.name)
            preview    = $preview
            wallpaper  = $wallpaper
            accent     = if ($p) { Format-Color $p.Accent } else { '' }
            background = if ($p) { Format-Color $p.Background } else { '' }
            foreground = if ($p) { Format-Color $p.Foreground } else { '' }
            mode       = if ($p) { "$($p.Mode)" } else { '' }
        }
    }
}

# ---------------------------------------------------------------- Omarchy's catalogue

# The themes of https://themes.omarchy.org: one JSON file (schema: omacom/omarchy-theme-registry)
# with every theme's repository and the commit the registry checked.
$MarketUrl = 'https://cdn.themes.omarchy.org/v1/catalog.min.json'
$MarketFile = Join-Path $env:LOCALAPPDATA 'Nerdium\cache\omarchy-themes.json'
$MarketMark = '.omarchy-catalogue.json'

# The catalogue's text, downloaded again when the kept copy is over six hours old (it is rebuilt
# that often). Without a network the kept copy serves; '' when there is none.
function Get-MarketText {
    $kept = Get-Item -LiteralPath $MarketFile -ErrorAction SilentlyContinue
    if (-not $kept -or $kept.LastWriteTimeUtc -lt [DateTime]::UtcNow.AddHours(-6)) {
        $part = "$MarketFile.$PID.part"
        try {
            [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            New-Item -ItemType Directory -Force (Split-Path -Parent $MarketFile) | Out-Null
            $ProgressPreference = 'SilentlyContinue'
            Invoke-WebRequest -UseBasicParsing -TimeoutSec 20 -Uri $MarketUrl -OutFile $part
            $new = [IO.File]::ReadAllText($part) | ConvertFrom-Json
            if ($new.schema_version -ne 1 -or @($new.themes).Count -eq 0) { throw 'not a catalogue this version can read' }
            Move-Item -Force -LiteralPath $part -Destination $MarketFile
        } catch {
            Write-Verbose "Omarchy's catalogue: $($_.Exception.Message)"
            Remove-Item -Force -LiteralPath $part -ErrorAction SilentlyContinue
        }
    }
    if (Test-Path -LiteralPath $MarketFile) { return [IO.File]::ReadAllText($MarketFile).Trim() }
    return ''
}

# One theme of the catalogue, or $null. Only an entry whose fields are safe to build paths and
# addresses from is returned.
function Find-MarketTheme([string]$Slug) {
    if ($Slug -notmatch '^[a-z0-9]([a-z0-9._-]*[a-z0-9])?$') { return $null }
    $text = Get-MarketText
    if (-not $text) { return $null }
    $t = @(($text | ConvertFrom-Json).themes) | Where-Object { $_.slug -ceq $Slug } | Select-Object -First 1
    if (-not $t -or $t.repo -notmatch '^https://github\.com/[\w.-]+/[\w.-]+$' -or $t.commit -notmatch '^[0-9a-f]{40}$') { return $null }
    return $t
}

# The theme at the commit the registry checked, and of it only what Nerdium reads: colours, bar
# and popup settings, pictures, the material and the licence. Scripts, QML and other apps'
# configuration stay out.
function Install-FromMarket($Theme, [string]$Dest) {
    $repo = $Theme.repo -replace '^https://github\.com/', ''
    Write-Host "Downloading $($Theme.name) from $($Theme.repo) (the author's repository)."
    $work = Join-Path ([IO.Path]::GetTempPath()) ('nerdium-theme-' + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Force $work | Out-Null
    try {
        $archive = Join-Path $work 'src.tar.gz'
        Save-Download "https://codeload.github.com/$repo/tar.gz/$($Theme.commit)" $archive
        & (Join-Path $env:SystemRoot 'System32\tar.exe') -xzf $archive -C $work
        if ($LASTEXITCODE -ne 0) { throw "Could not unpack $repo" }
        $top = (Get-ChildItem -LiteralPath $work -Directory | Select-Object -First 1).FullName
        $new = Join-Path $work 'theme'
        New-Item -ItemType Directory $new | Out-Null
        $wanted = '^(' + (@(
                '(colors|alacritty|shell\.[\w-]+)\.toml', 'light\.mode'
                'preview\.(png|jpe?g|webp)', 'backgrounds\\[^\\]+\.(png|jpe?g|webp|bmp)'
                'backgrounds\\animated\\[^\\]+\.(png|jpe?g|webp|gif|mp4|m4v|mov|wmv|avi|mkv|webm)'
                'nerdium\\material\.json', '(LICEN[CS]E|COPYING|CREDITS|README|NOTICE)[\w.-]*'
            ) -join '|') + ')$'
        foreach ($f in Get-ChildItem -LiteralPath $top -Recurse -File -Force) {
            if ($f.Attributes -band [IO.FileAttributes]::ReparsePoint) { continue }
            $rel = $f.FullName.Substring($top.Length + 1)
            if ($rel -notmatch $wanted) { continue }
            $to = Join-Path $new $rel
            New-Item -ItemType Directory -Force (Split-Path -Parent $to) | Out-Null
            Move-Item -LiteralPath $f.FullName -Destination $to
        }
        Get-Palette $new | Out-Null   # fails here, before anything is installed, if it is not a theme
        Write-Utf8 (Join-Path $new $MarketMark) ([ordered]@{ slug = $Theme.slug; repo = $Theme.repo; commit = $Theme.commit } | ConvertTo-Json)
        if (Test-Path -LiteralPath $Dest) { Remove-Item -LiteralPath $Dest -Recurse -Force }
        Move-Item -LiteralPath $new -Destination $Dest
    } finally {
        Remove-Item -LiteralPath $work -Recurse -Force -ErrorAction SilentlyContinue
    }
}

# For the menu: the catalogue as it is, and the names of the installed themes.
function Write-Market {
    [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
    $text = Get-MarketText
    $names = (@(Get-ThemeNames) | ForEach-Object { ConvertTo-Json -Compress $_ }) -join ','
    [Console]::Out.WriteLine('{"installed":[' + $names + '],"catalogue":' + $(if ($text) { $text } else { 'null' }) + '}')
}

function Show-Catalog {
    $installed = Get-ThemeNames
    $current = Get-CurrentTheme
    $lib = Get-Library
    if ($lib.Count -eq 0) { Write-Host 'No theme library found (themes\sources.json).'; return }
    $label = @{ 'nerdium' = 'nerdium      '; 'bundled' = 'bundled      '; 'config-only' = 'config+fetch '; 'catalog' = 'from author  ' }
    foreach ($t in $lib | Sort-Object @{ e = { @('nerdium', 'bundled', 'config-only', 'catalog').IndexOf($_.tier) } }, @{ e = { - $_.stars } }) {
        $mark = if ($t.name -eq $current) { '*' } elseif ($installed -contains $t.name) { '+' } else { ' ' }
        '{0} {1}{2,-22} {3,4} stars  {4}' -f $mark, $label[$t.tier], $t.name, $t.stars, $t.repo
    }
    Write-Host ''
    Write-Host '* active  + installed.  nerdium: made for Nerdium, ships complete;  bundled: ships complete;  config+fetch: wallpapers come from the author;  from author: whole theme comes from the author.'
}

# ---------------------------------------------------------------- community

# Themes on GitHub tagged nerdium-theme or omarchy-theme. Unauthenticated: GitHub allows 10
# searches a minute.
function Find-Themes([string]$Term) {
    $lib = Get-Library
    $seen = @{}
    $rows = @()
    foreach ($topic in 'nerdium-theme', 'omarchy-theme') {
        $q = "topic:$topic"
        if ($Term) { $q = "$Term $q" }
        $url = 'https://api.github.com/search/repositories?per_page=50&sort=stars&q=' + [Uri]::EscapeDataString($q)
        try {
            $res = Invoke-RestMethod -UseBasicParsing -Uri $url -Headers @{ 'User-Agent' = 'nerdium-theme-search' }
        } catch {
            Write-Warning "GitHub search failed: $($_.Exception.Message)"
            continue
        }
        foreach ($r in $res.items) {
            if ($seen.ContainsKey($r.full_name)) { continue }
            $seen[$r.full_name] = $true
            $known = $lib | Where-Object { $_.repo -eq $r.full_name } | Select-Object -First 1
            $rows += [pscustomobject]@{
                Stars   = $r.stargazers_count
                Licence = if ($r.license -and $r.license.spdx_id -ne 'NOASSERTION') { $r.license.spdx_id } else { '-' }
                Repo    = $r.full_name
                Library = if ($known) { $known.name } else { '' }
                Nerdium = ($r.topics -contains 'nerdium-theme')
            }
        }
    }
    if ($rows.Count -eq 0) { Write-Host 'No themes found.'; return }
    foreach ($row in $rows | Sort-Object Stars -Descending) {
        $tag = if ($row.Library) { "in library as '$($row.Library)'" } elseif ($row.Nerdium) { 'nerdium-theme' } else { '' }
        '{0,5}  {1,-12} {2,-55} {3}' -f $row.Stars, $row.Licence, $row.Repo, $tag
    }
    Write-Host ''
    Write-Host 'Install one: waku-theme install <owner/repo>. Library themes install by name: waku-theme install <name>.'
}

function Get-TemplateDir {
    $candidates = @()
    if ($env:NERDIUM_HOME) { $candidates += (Join-Path $env:NERDIUM_HOME 'templates\theme') }
    $candidates += (Join-Path (Split-Path -Parent $PSScriptRoot) 'templates\theme')
    $candidates += (Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'templates\theme')
    foreach ($c in $candidates) { if (Test-Path (Join-Path $c 'colors.toml')) { return $c } }
    throw 'The theme template was not found (templates\theme). Reinstall Nerdium.'
}

# A new theme folder from the template: colors.toml, shell.bar.toml, shell.popups.toml, README,
# LICENSE and backgrounds\.
function New-Theme([string]$Name) {
    if (-not $Name) { throw 'Give the new theme a name: waku-theme new my-theme' }
    $dest = if ([IO.Path]::IsPathRooted($Name)) { $Name } else { Join-Path (Get-Location) $Name }
    if (Test-Path $dest) { throw "$dest already exists." }
    Copy-Item -Recurse (Get-TemplateDir) $dest
    $leaf = Split-Path -Leaf $dest
    $title = (Get-Culture).TextInfo.ToTitleCase(($leaf -replace '[-_]', ' '))
    $readme = Join-Path $dest 'README.md'
    [IO.File]::WriteAllText($readme, ([IO.File]::ReadAllText($readme) -replace 'THEME_TITLE', $title -replace 'THEME_REPO', "omarchy-$leaf-theme"), (New-Object Text.UTF8Encoding($false)))
    $licence = Join-Path $dest 'LICENSE'
    [IO.File]::WriteAllText($licence, ([IO.File]::ReadAllText($licence) -replace 'YEAR', (Get-Date).Year), (New-Object Text.UTF8Encoding($false)))
    Write-Host "Created $dest"
    Write-Host ''
    Write-Host 'Next:'
    Write-Host '  1. Edit colors.toml (the palette) and shell.bar.toml (the bar); put YOUR_NAME in LICENSE and README.md.'
    Write-Host '  2. Add wallpapers to backgrounds\ and credit each one in README.md.'
    Write-Host "  3. Try it:   waku-theme install `"$dest`"   (again after changes: waku-theme remove $leaf first)"
    Write-Host '  4. Share it: push to GitHub as omarchy-<name>-theme with the topics nerdium-theme and omarchy-theme.'
    Write-Host '     Guide: https://github.com/elazarza/nerdiumshell/blob/main/docs/community/theme-guide.md'
}

function Invoke-Install([string]$Source) {
    if (-not $Source) { throw 'Give a theme: a library name (waku-theme catalog), a git URL, owner/repo on GitHub, or a folder.' }
    if (-not (Test-Path $ThemesDir)) { New-Item -ItemType Directory -Force $ThemesDir | Out-Null }

    $entry = Get-Library | Where-Object { $_.name -eq $Source } | Select-Object -First 1
    if ($entry -and -not (Test-Path $Source)) {
        $dest = Join-Path $ThemesDir $entry.name
        if (Test-Path $dest) { throw "Theme '$($entry.name)' is already installed. Use: waku-theme set $($entry.name)" }
        Install-FromLibrary $entry $dest
        Get-Palette $dest | Out-Null
        Write-Host "Installed '$($entry.name)' ($($entry.tier)) in $dest"
        if (-not $NoSet) { Invoke-Apply $entry.name }
        return
    }

    # "omarchy:<name>" (the menu), or a bare name the library does not have.
    if ($Source -match '^omarchy:(.+)$' -or ($Source -match '^([\w.-]+)$' -and -not (Test-Path $Source))) {
        $slug = $Matches[1]
        $theme = Find-MarketTheme $slug
        if (-not $theme) { throw "No theme '$slug' in Nerdium's library or Omarchy's catalogue (or the catalogue could not be downloaded)." }
        $dest = Join-Path $ThemesDir $slug
        if (Test-Path $dest) { throw "Theme '$slug' is already installed. Use: waku-theme set $slug" }
        Install-FromMarket $theme $dest
        Write-Host "Installed '$slug' in $dest"
        if (-not $NoSet) { Invoke-Apply $slug }
        return
    }

    $name = ConvertTo-ThemeName $Source
    $dest = Join-Path $ThemesDir $name
    if (Test-Path $dest) { throw "Theme '$name' is already installed. Use: waku-theme update $name" }

    if (Test-Path $Source) {
        Copy-Item -Recurse $Source $dest
    } else {
        $url = if ($Source -match '^[\w.-]+/[\w.-]+$') { "https://github.com/$Source.git" } else { $Source }
        if ($url -notmatch '^(https://|git@)') { throw "Not a git URL: $Source" }
        & git clone --quiet --depth 1 $url $dest
        if ($LASTEXITCODE -ne 0) { throw "git clone failed for $url" }
    }
    Get-Palette $dest | Out-Null   # fails early if it is not a theme
    Write-Host "Installed '$name' in $dest"
    if (-not $NoSet) { Invoke-Apply $name }
}

function Invoke-Update([string]$Name) {
    $names = if ($Name) { @($Name) } else { Get-ThemeNames }
    foreach ($n in $names) {
        $dir = Get-ThemeDir $n
        if (Test-Path (Join-Path $dir '.git')) {
            & git -C $dir pull --quiet --ff-only
            Write-Host "Updated '$n'."
            continue
        }
        # From Omarchy's catalogue: the commit it checked last.
        $mark = Join-Path $dir $MarketMark
        if (Test-Path -LiteralPath $mark) {
            $was = [IO.File]::ReadAllText($mark) | ConvertFrom-Json
            $theme = Find-MarketTheme $was.slug
            if ($theme -and $theme.commit -ne $was.commit) {
                try { Install-FromMarket $theme $dir; Write-Host "Updated '$n'." }
                catch { Write-Warning "'$n' was not updated: $($_.Exception.Message)" }
            }
        }
    }
    $current = Get-CurrentTheme
    if ($current -and $names -contains $current) { $script:NoWallpaper = $true; Invoke-Apply $current }
}

function Write-Json($Value) {
    # One line of UTF-8 JSON on stdout, for the Nerdium menu.
    [Console]::OutputEncoding = New-Object Text.UTF8Encoding($false)
    [Console]::Out.WriteLine(($Value | ConvertTo-Json -Depth 6 -Compress))
}

# Picks image files: the paths given, or an Open dialog when none are.
function Select-Images([string[]]$Paths) {
    if ($Paths) { return @($Paths | Where-Object { Test-Path -LiteralPath $_ } | ForEach-Object { (Resolve-Path -LiteralPath $_).Path }) }
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.OpenFileDialog
    $dialog.Title = 'Add backgrounds'
    $dialog.Filter = 'Images (*.png;*.jpg;*.jpeg;*.bmp;*.webp)|*.png;*.jpg;*.jpeg;*.bmp;*.webp'
    $dialog.Multiselect = $true
    $dialog.InitialDirectory = [Environment]::GetFolderPath('MyPictures')
    if ($dialog.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return @() }
    return @($dialog.FileNames)
}

function Invoke-Wallpaper([string]$Which, [string[]]$Files) {
    $current = Get-CurrentTheme
    if (-not $current) { throw 'No theme is active.' }
    $walls = @(Get-Wallpapers (Get-ThemeDir $current))
    $extras = Get-ExtrasDir $current
    $now = if (Test-Path $StateFile) { ([IO.File]::ReadAllText($StateFile)).Trim() } else { '' }
    $animated = @(Get-AnimatedWallpapers (Get-ThemeDir $current))
    $pinned = Get-PinnedAnimated
    if ($pinned) { $now = $pinned }
    switch ($Which) {
        'list' {
            if ($Json) {
                $isExtra = { param($f) $f.StartsWith($extras, [StringComparison]::OrdinalIgnoreCase) }
                Write-Json ([ordered]@{
                    theme   = $current
                    current = $now
                    extras  = $extras
                    files   = @(@($walls | ForEach-Object { [ordered]@{ path = $_; name = (Split-Path -Leaf $_); extra = (& $isExtra $_); animated = $false; poster = '' } }) +
                                @($animated | ForEach-Object { [ordered]@{ path = $_.path; name = (Split-Path -Leaf $_.path); extra = (& $isExtra $_.path); animated = $true; poster = $_.poster } }))
                })
            } else {
                $walls + @($animated | ForEach-Object { $_.path }) | ForEach-Object { if ($_ -eq $now) { "* $(Split-Path -Leaf $_)" } else { "  $(Split-Path -Leaf $_)" } }
            }
            return
        }
        'set' {
            $file = @($Files)[0]
            if (-not $file -or -not (Test-Path -LiteralPath $file)) { throw 'Give an image or video file: waku-theme wallpaper set <file>' }
            $full = (Resolve-Path -LiteralPath $file).Path
            if ([IO.Path]::GetExtension($full) -match $AnimatedExt) {
                Set-AnimatedWallpaper $full
                Write-Host "Animated wallpaper: $(Split-Path -Leaf $file)"
            } else {
                Set-Wallpaper $full
                Write-Host "Wallpaper: $(Split-Path -Leaf $file)"
            }
            return
        }
        'add' {
            $picked = Select-Images $Files
            if ($picked.Count -eq 0) { Write-Host 'Nothing added.'; return }
            New-Item -ItemType Directory -Force $extras | Out-Null
            foreach ($f in $picked) { Copy-Item -LiteralPath $f -Destination $extras -Force }
            Write-Host "Added $($picked.Count) background(s) to '$current' ($extras)."
            return
        }
        'remove' {
            foreach ($f in @($Files)) {
                if (-not $f.StartsWith($extras, [StringComparison]::OrdinalIgnoreCase)) { throw "Only your own backgrounds can be removed (those in $extras)." }
                Remove-Item -LiteralPath $f -Force
                Write-Host "Removed $(Split-Path -Leaf $f)."
            }
            return
        }
        'folder' { New-Item -ItemType Directory -Force $extras | Out-Null; Invoke-Item $extras; return }
    }
    if ($walls.Count -eq 0) { throw "'$current' has no backgrounds." }
    $i = [Array]::IndexOf($walls, $now)
    if ($Which -eq 'previous') { $i = if ($i -le 0) { $walls.Count - 1 } else { $i - 1 } } else { $i = ($i + 1) % $walls.Count }
    Set-Wallpaper $walls[$i]
    Write-Host "Wallpaper: $(Split-Path -Leaf $walls[$i])"
}

# ---------------------------------------------------------------- rotation (from wallrotate)
#
# The same bookkeeping as github.com/elazarza/wallrotate: a shuffled playlist kept as a seed and a
# cursor (no repeats until every wallpaper has been shown, then a new shuffle), the time of the
# last rotation (so a rotation missed while the PC was off happens on the next start), and per
# screen wallpapers through the shell's IDesktopWallpaper.

$RotateFile = Join-Path $ThemesDir '.rotate.json'

function Initialize-DesktopWallpaper {
    if ('NerdiumDesktopWallpaper' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential)] public struct NerdiumRect { public int Left, Top, Right, Bottom; }
[ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IDesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID, [MarshalAs(UnmanagedType.LPWStr)] string wallpaper);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint monitorIndex);
    uint GetMonitorDevicePathCount();
    NerdiumRect GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    void SetBackgroundColor(uint color);
    uint GetBackgroundColor();
    void SetPosition(int position);
    int GetPosition();
}
[ComImport, Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")] class DesktopWallpaperClass { }
public static class NerdiumDesktopWallpaper {
    static IDesktopWallpaper Api() { return (IDesktopWallpaper)new DesktopWallpaperClass(); }
    // Active screens, left to right then top to bottom (detached ones have no rectangle).
    public static string[] Monitors() {
        var api = Api();
        var list = new List<KeyValuePair<NerdiumRect, string>>();
        uint n = api.GetMonitorDevicePathCount();
        for (uint i = 0; i < n; i++) {
            string id = api.GetMonitorDevicePathAt(i);
            if (string.IsNullOrEmpty(id)) continue;
            try {
                NerdiumRect r = api.GetMonitorRECT(id);
                if (r.Right > r.Left && r.Bottom > r.Top) list.Add(new KeyValuePair<NerdiumRect, string>(r, id));
            } catch { }
        }
        list.Sort((a, b) => a.Key.Left != b.Key.Left ? a.Key.Left.CompareTo(b.Key.Left) : a.Key.Top.CompareTo(b.Key.Top));
        var ids = new string[list.Count];
        for (int i = 0; i < list.Count; i++) ids[i] = list[i].Value;
        return ids;
    }
    public static void Set(string monitor, string file) { var api = Api(); api.SetPosition(4 /* fill */); api.SetWallpaper(monitor, file); }
}
'@
}

# The playlist order for a seed: Fisher-Yates over the pool in name order.
function Get-Shuffled([string[]]$Pool, [int]$Seed) {
    $order = [string[]]$Pool.Clone()
    $rng = New-Object System.Random $Seed
    for ($i = $order.Length - 1; $i -gt 0; $i--) {
        $j = $rng.Next($i + 1)
        $t = $order[$i]; $order[$i] = $order[$j]; $order[$j] = $t
    }
    return , $order
}

function Get-RotatePools {
    # The library: a folder of your own (scanned recursively; dot-folders skipped, as WallRotate
    # does), else the active theme's backgrounds and the ones you added to it.
    $files = @()
    if ($Folder) {
        if (-not (Test-Path -LiteralPath $Folder)) { throw "The wallpaper folder '$Folder' does not exist." }
        $root = (Resolve-Path -LiteralPath $Folder).Path.TrimEnd('\')
        $files = @(Get-ChildItem -LiteralPath $root -Recurse -File -ErrorAction SilentlyContinue |
                   Where-Object { $_.FullName.Substring($root.Length) -notmatch '\\\.[^\\]+\\' })
        $source = "folder:$root"
    } else {
        $current = Get-CurrentTheme
        if (-not $current) { throw 'No theme is active.' }
        $dir = Get-ThemeDir $current
        foreach ($bg in @((Join-Path $dir 'backgrounds'), (Get-ExtrasDir $current))) {
            if (Test-Path $bg) { $files += @(Get-ChildItem $bg -File) }
        }
        # And the theme's animated backgrounds (backgrounds\animated\; their posters are not stills).
        $animatedFiles = @(Get-AnimatedWallpapers $dir | ForEach-Object { Get-Item -LiteralPath $_.path })
        $files += $animatedFiles
        $root = ''
        $source = "theme:$current"
    }
    $still = @($files | Where-Object { $_.Extension -match '^\.(png|jpe?g|bmp|webp)$' } | Sort-Object FullName | ForEach-Object { $_.FullName })
    # Animated: GIFs and videos (what Media Foundation opens), and with -AnimatedFolders only those
    # under a folder of one of those names (WallRotate's animated_dirs; empty: from anywhere).
    $names = @($AnimatedFolders -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    $anim = @($files | Where-Object {
            ($_.Extension -match '^\.gif$' -and -not $NoGifs) -or
            ($_.Extension -match '^\.(mp4|m4v|mov|wmv|avi|mkv|webm)$' -and -not $NoVideos)
        } | Where-Object {
            if (-not $root -or $names.Count -eq 0) { return $true }
            $parts = @($_.DirectoryName.Substring($root.Length) -split '\\' | Where-Object { $_ })
            foreach ($p in $parts) { if ($names -contains $p) { return $true } }
            return $false
        } | Sort-Object FullName | ForEach-Object { $_.FullName })
    return [pscustomobject]@{ source = $source; still = $still; anim = $anim }
}

# The next file of a playlist kept as a seed and a cursor: a new shuffle when it runs out.
function Get-NextFromPlaylist([string[]]$Pool, [hashtable]$Play) {
    if ($Play.cursor -ge $Pool.Count) {
        $Play.seed = Get-Random -Maximum ([int]::MaxValue); $Play.cursor = 0
    }
    $order = if ($NoShuffle) { $Pool } else { Get-Shuffled $Pool $Play.seed }
    $file = $order[$Play.cursor]
    $Play.cursor++
    return $file
}

function Get-RotateScreens {
    try { Initialize-DesktopWallpaper; $ids = @([NerdiumDesktopWallpaper]::Monitors()) } catch { $ids = @() }
    if ($ids.Count -eq 0) { $ids = @('') }
    return , $ids
}

function Set-ScreenWallpaper([string]$Id, [string]$File) {
    if ($Id) { [NerdiumDesktopWallpaper]::Set($Id, $File) } else { Set-Wallpaper $File }
}

# A field of the rotation state, or `Default` when an older state file has none.
function Get-StateValue($State, [string]$Name, $Default) {
    if ($null -ne $State -and $null -ne $State.PSObject.Properties[$Name]) { return $State.$Name }
    return $Default
}

function Invoke-Rotate {
    $pools = Get-RotatePools
    $state = if (Test-Path $RotateFile) { Get-Content -Raw -Encoding UTF8 $RotateFile | ConvertFrom-Json } else { $null }
    $stateSource = if ($state -and $state.PSObject.Properties.Name -contains 'source') { $state.source } elseif ($state) { "theme:$($state.theme)" } else { '' }
    $nowUnix = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds()
    if ($IfDue -and $state -and $stateSource -eq $pools.source -and ($nowUnix - [long](Get-StateValue $state 'lastRotate' 0)) -lt ($Minutes * 60)) { return }

    $screens = Get-RotateScreens
    $previous = @()
    if ($state -and $state.PSObject.Properties.Name -contains 'live') { $previous = @($state.live) }
    $history = @()
    if ($state -and $state.PSObject.Properties.Name -contains 'history') { $history = @($state.history) }

    # Show: what each screen has now.
    if ($Show) {
        for ($i = 0; $i -lt $screens.Count; $i++) {
            $e = if ($i -lt $previous.Count) { $previous[$i] } else { $null }
            $what = if ($e -and $e.animated) { "$(Split-Path -Leaf $e.animated) (animated)" } elseif ($e -and $e.still) { Split-Path -Leaf $e.still } else { '(not set by Nerdium)' }
            Write-Host ("Screen {0}: {1}" -f ($i + 1), $what)
        }
        return
    }

    if ($Previous) {
        if ($history.Count -eq 0) { Write-Host 'No earlier wallpapers to go back to.'; return }
        $back = @($history[-1].live)
        $history = @($history | Select-Object -First ($history.Count - 1))
        for ($i = 0; $i -lt $screens.Count -and $i -lt $back.Count; $i++) {
            if ($back[$i].still) { Set-ScreenWallpaper $screens[$i] $back[$i].still }
        }
        $live = $back
    } else {
        if ($pools.still.Count -eq 0 -and ($AnimatedMode -eq 'off' -or $pools.anim.Count -eq 0)) {
            Write-Host 'There are no backgrounds to rotate.'; return
        }
        # A new library or a changed pool starts new playlists.
        $fresh = -not $state -or $stateSource -ne $pools.source -or [int](Get-StateValue $state 'poolLen' -1) -ne $pools.still.Count -or [bool](Get-StateValue $state 'shuffle' $true) -ne (-not $NoShuffle)
        $stillPlay = @{ seed = $(if ($fresh) { Get-Random -Maximum ([int]::MaxValue) } else { [int](Get-StateValue $state 'seed' 0) }); cursor = $(if ($fresh) { 0 } else { [int](Get-StateValue $state 'cursor' 0) }) }
        $animFresh = $fresh -or [int](Get-StateValue $state 'apoolLen' -1) -ne $pools.anim.Count
        $animPlay = @{ seed = $(if ($animFresh) { Get-Random -Maximum ([int]::MaxValue) } else { [int](Get-StateValue $state 'aseed' 0) }); cursor = $(if ($animFresh) { 0 } else { [int](Get-StateValue $state 'acursor' 0) }) }

        # Which screens change: one (-Screen), the chosen ones (-Screens), else all.
        $only = @()
        if ($Screen -gt 0) { $only = @($Screen) }
        elseif ($Screens) { $only = @($Screens -split ',' | ForEach-Object { [int]$_.Trim() } | Where-Object { $_ -gt 0 }) }

        $live = @()
        $shared = $null  # one pick for every screen when not -PerMonitor
        for ($i = 0; $i -lt $screens.Count; $i++) {
            $old = if ($i -lt $previous.Count) { $previous[$i] } else { $null }
            $keep = $only.Count -gt 0 -and -not ($only -contains ($i + 1))
            if ($keep) {
                $live += [pscustomobject]@{ still = $(if ($old) { $old.still } else { '' }); animated = $(if ($old) { $old.animated } else { '' }) }
                continue
            }
            if (-not $PerMonitor -and $shared) { $pick = $shared }
            else {
                # Animated or still: 'always' animates every screen, 'mixed' each screen with -Chance.
                $animate = $pools.anim.Count -gt 0 -and ($AnimatedMode -eq 'always' -or ($AnimatedMode -eq 'mixed' -and (Get-Random -Minimum 0.0 -Maximum 1.0) -lt $Chance))
                if ($pools.still.Count -eq 0) { $animate = $pools.anim.Count -gt 0 }
                if ($animate) {
                    $pick = [pscustomobject]@{ still = $(if ($old) { $old.still } else { '' }); animated = (Get-NextFromPlaylist $pools.anim $animPlay) }
                } else {
                    $pick = [pscustomobject]@{ still = (Get-NextFromPlaylist $pools.still $stillPlay); animated = '' }
                }
                if (-not $PerMonitor) { $shared = $pick }
            }
            if ($pick.still -and -not $pick.animated) { Set-ScreenWallpaper $screens[$i] $pick.still }
            $live += $pick
        }
        if ($previous.Count -gt 0) {
            $history = @($history) + @([pscustomobject]@{ live = $previous })
            if ($history.Count -gt 10) { $history = @($history | Select-Object -Last 10) }
        }
    }

    $first = @($live | Where-Object { $_.still } | Select-Object -First 1)
    if ($first.Count) { Write-Utf8 $StateFile $first[0].still }
    $newState = [ordered]@{
        source = $pools.source
        theme = $(if ($pools.source -like 'theme:*') { $pools.source.Substring(6) } else { '' })
        seed = $(if ($Previous) { [int](Get-StateValue $state 'seed' 0) } else { $stillPlay.seed })
        cursor = $(if ($Previous) { [int](Get-StateValue $state 'cursor' 0) } else { $stillPlay.cursor })
        poolLen = $pools.still.Count
        aseed = $(if ($Previous) { [int](Get-StateValue $state 'aseed' 0) } else { $animPlay.seed })
        acursor = $(if ($Previous) { [int](Get-StateValue $state 'acursor' 0) } else { $animPlay.cursor })
        apoolLen = $pools.anim.Count
        shuffle = (-not $NoShuffle)
        lastRotate = $(if (($Previous -or $Screen -gt 0) -and $state) { [long](Get-StateValue $state 'lastRotate' $nowUnix) } else { $nowUnix })
        screens = @($live | ForEach-Object { $_.still })
        live = @($live)
        history = @($history)
    }
    Write-Utf8 $RotateFile (($newState | ConvertTo-Json -Depth 6) + "`n")
    $names = for ($i = 0; $i -lt $live.Count; $i++) {
        if ($live[$i].animated) { (Split-Path -Leaf $live[$i].animated) + ' (animated)' } elseif ($live[$i].still) { Split-Path -Leaf $live[$i].still } else { '-' }
    }
    Write-Host ("Rotated: " + ($names -join ', '))
}

# ---------------------------------------------------------------- font

# fontFamily in theme.overrides.toml (kept across themes), then the active theme again.
function Set-ThemeFont([string]$Family) {
    if (-not $Family) { throw 'Give a font family, or "default": waku-theme font "JetBrainsMono NF"' }
    $file = Join-Path $ConfigHome 'theme.overrides.toml'
    $lines = if (Test-Path $file) { @([IO.File]::ReadAllLines($file) | Where-Object { $_ -notmatch '^\s*fontFamily\s*=' }) } else { @() }
    if ($Family -ne 'default') { $lines += "fontFamily = `"$Family`"" }
    Write-Utf8 $file (($lines -join "`n") + "`n")
    $c = Get-CurrentTheme
    if ($c) { $script:NoWallpaper = $true; Invoke-Apply $c }
    Write-Host $(if ($Family -eq 'default') { 'Font: the theme default.' } else { "Font: $Family" })
}

switch ($Command) {
    'install' { Invoke-Install $Target }
    'catalog' {
        if ($Json) {
            Write-Json @(Get-CatalogCards)
        } else { Show-Catalog }
    }
    'marketplace' {
        if ($Json) { Write-Market } else {
            $text = Get-MarketText
            if (-not $text) { throw "Omarchy's catalogue could not be downloaded." }
            foreach ($t in @(($text | ConvertFrom-Json).themes) | Sort-Object stars -Descending) { '{0,5} stars  {1,-36} {2}' -f $t.stars, $t.slug, $t.author }
        }
    }
    'search' { Find-Themes $Target }
    'new' { New-Theme $Target }
    'set' { Invoke-Apply $Target }
    'apply' { $n = if ($Target) { $Target } else { Get-CurrentTheme }; Invoke-Apply $n }
    'list' {
        $current = Get-CurrentTheme
        if ($Json) {
            $lib = Get-Library
            Write-Json @(Get-ThemeNames | ForEach-Object {
                $dir = Get-ThemeDir $_
                $entry = $lib | Where-Object name -eq $_ | Select-Object -First 1
                $walls = @(Get-Wallpapers $dir)
                $preview = @('preview.png', 'preview.jpg', 'preview.webp', 'preview-full.png') | ForEach-Object { Join-Path $dir $_ } | Where-Object { Test-Path $_ } | Select-Object -First 1
                $p = try { Get-Palette $dir } catch { $null }
                [ordered]@{
                    name       = $_
                    title      = if ($entry) { $entry.title } else { (Get-Culture).TextInfo.ToTitleCase(($_ -replace '-', ' ')) }
                    current    = ($_ -eq $current)
                    preview    = if ($preview) { $preview } else { '' }
                    wallpaper  = if ($walls.Count) { $walls[0] } else { '' }
                    wallpapers = $walls.Count
                    accent     = if ($p) { Format-Color $p.Accent } else { '' }
                    background = if ($p) { Format-Color $p.Background } else { '' }
                    foreground = if ($p) { Format-Color $p.Foreground } else { '' }
                }
            })
            return
        }
        foreach ($n in Get-ThemeNames) { if ($n -eq $current) { "* $n" } else { "  $n" } }
    }
    'current' { $c = Get-CurrentTheme; if ($c) { $c } else { Write-Host 'No theme is active.'; exit 1 } }
    'update' { Invoke-Update $Target }
    'remove' {
        $dir = Get-ThemeDir $Target
        if ((Get-CurrentTheme) -eq $Target) { throw "'$Target' is active; set another theme first." }
        Remove-Item -Recurse -Force $dir
        Write-Host "Removed '$Target'."
    }
    'wallpaper' { Invoke-Wallpaper $(if ($Target) { $Target } else { 'next' }) $Rest }
    'rotate' { Invoke-Rotate }
    'font' { Set-ThemeFont $Target }
    'apps' {
        . (Join-Path $PSScriptRoot 'app-themes.ps1')
        Invoke-Apps $(if ($Target) { $Target } else { 'status' })
    }
    'fonts' {
        Install-NerdFont
        # Re-apply in a new process: this one's font list predates the install.
        if (Get-CurrentTheme) {
            & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath apply -NoWallpaper
        }
    }
    default { Get-Help $PSCommandPath -Detailed }
}
