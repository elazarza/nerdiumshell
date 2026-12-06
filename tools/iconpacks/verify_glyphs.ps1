# Checks that every glyph of the bundled icon packs exists in its font. Exit code: missing glyphs.
Add-Type -AssemblyName PresentationCore
$fonts = @{
    'fluent'  = "$env:WINDIR\Fonts\SegoeIcons.ttf"
    'classic' = "$env:WINDIR\Fonts\segmdl2.ttf"
    'nerd'    = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts\JetBrainsMonoNerdFontPropo-Regular.ttf"
}
$packs = Join-Path (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)) 'iconpacks'
$bad = 0
foreach ($p in $fonts.Keys) {
    $face = New-Object System.Windows.Media.GlyphTypeface (New-Object Uri $fonts[$p])
    $map = $face.CharacterToGlyphMap
    $pack = Get-Content -Raw -Encoding UTF8 (Join-Path $packs "$p.json") | ConvertFrom-Json
    $missing = @()
    foreach ($prop in $pack.glyphs.PSObject.Properties) {
        $s = $prop.Value
        if (-not $s) { continue }
        $cp = [char]::ConvertToUtf32($s, 0)
        if (-not $map.ContainsKey($cp)) { $missing += ('{0}=U+{1:X4}' -f $prop.Name, $cp) }
    }
    "{0,-8} {1} glyphs, missing: {2}" -f $p, @($pack.glyphs.PSObject.Properties).Count, $(if ($missing) { $missing -join ', ' } else { 'none' })
    $bad += $missing.Count
}
exit $bad
