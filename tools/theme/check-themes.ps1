<#
.SYNOPSIS
    Enforce the theme bundling policy (themes/README.md). Exit 1 on any violation.

.DESCRIPTION
    - bundled: configuration AND wallpaper licences on the allowlist (never NC or ND), evidence and
      attribution recorded, an author licence file in the folder, theme.json matching sources.json.
    - config-only: configuration licence on the allowlist, licence file present, NO image files.
    - catalog: no files in this repository.
    - nerdium: made in this repository (themes/nerdium/<name>), no commit; the same licence,
      attribution and palette rules as bundled, and a theme.json is not needed.
    - every folder under themes/bundled and themes/config-only is listed in sources.json, and every
      theme folder has a palette (colors.toml or alacritty.toml).
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$themesDir = Join-Path $root 'themes'
$sources = (Get-Content -Raw -Encoding UTF8 (Join-Path $themesDir 'sources.json') | ConvertFrom-Json).themes

$configAllow = @('MIT', '0BSD', 'ISC', 'BSD-2-Clause', 'BSD-3-Clause', 'Apache-2.0', 'Unlicense', 'CC0-1.0',
    'MPL-2.0', 'GPL-2.0-only', 'GPL-2.0-or-later', 'GPL-3.0-only', 'GPL-3.0-or-later',
    'LGPL-2.1-only', 'LGPL-2.1-or-later', 'LGPL-3.0-only', 'LGPL-3.0-or-later')
$backgroundAllow = @('MIT', '0BSD', 'ISC', 'BSD-2-Clause', 'BSD-3-Clause', 'Apache-2.0', 'Unlicense', 'CC0-1.0',
    'CC-BY-3.0', 'CC-BY-4.0', 'CC-BY-SA-3.0', 'CC-BY-SA-4.0', 'GPL-2.0-only', 'GPL-2.0-or-later',
    'GPL-3.0-only', 'GPL-3.0-or-later')
$imageExt = '^\.(png|jpe?g|webp|bmp|gif|tiff?|mp4|webm|mov|mkv)$'

$errors = New-Object System.Collections.Generic.List[string]
function Fail([string]$Message) { $script:errors.Add($Message) }

$names = @{}
foreach ($t in $sources) {
    $n = $t.name
    if ($names.ContainsKey($n)) { Fail "${n}: listed twice in sources.json" }
    $names[$n] = $true
    if ($n -notmatch '^[a-z0-9][a-z0-9-]*$') { Fail "${n}: name must be lower-case letters, digits and dashes" }
    if ($t.tier -ne 'nerdium' -and $t.commit -notmatch '^[0-9a-f]{40}$') { Fail "${n}: commit must be a full 40-character SHA" }
    if (-not $t.repo -or $t.repo -notmatch '^[\w.-]+/[\w.-]+$') { Fail "${n}: repo must be owner/name" }
    if ($t.tier -in 'config-only', 'catalog' -and "$($t.PSObject.Properties['preview'].Value)" -notmatch '^[\w./-]+\.(png|jpe?g|webp)$') { Fail "${n}: preview (the picture's path in the author's repository) is required" }
    if (-not $t.evidence) { Fail "${n}: evidence (why this tier) is required" }

    $bundledDir = Join-Path (Join-Path $themesDir 'bundled') $n
    $configDir = Join-Path (Join-Path $themesDir 'config-only') $n
    $ownDir = Join-Path (Join-Path $themesDir 'nerdium') $n

    switch ($t.tier) {
        'catalog' {
            if ((Test-Path $bundledDir) -or (Test-Path $configDir) -or (Test-Path $ownDir)) { Fail "${n}: catalog themes must have no files in the repository" }
        }
        'nerdium' {
            if ((Test-Path $bundledDir) -or (Test-Path $configDir)) { Fail "${n}: has a folder in the wrong tier" }
            if (-not (Test-Path $ownDir)) { Fail "${n}: folder themes/nerdium/$n missing"; break }
            if ($configAllow -notcontains $t.configLicense) { Fail "${n}: configuration licence '$($t.configLicense)' is not on the allowlist" }
            if ($backgroundAllow -notcontains $t.backgroundsLicense) { Fail "${n}: wallpaper licence '$($t.backgroundsLicense)' is not on the allowlist" }
            if (-not $t.attribution) { Fail "${n}: attribution is required" }
            if (@(Get-ChildItem -LiteralPath $ownDir -File | Where-Object { $_.Name -match '^(license|licence|copying)' }).Count -eq 0) { Fail "${n}: no licence file (LICENSE) in the folder" }
            if (-not ((Test-Path (Join-Path $ownDir 'colors.toml')) -or (Test-Path (Join-Path $ownDir 'alacritty.toml')))) { Fail "${n}: no palette (colors.toml or alacritty.toml)" }
            $stray = @(Get-ChildItem -LiteralPath $ownDir -Recurse -File | Where-Object { $_.Extension.ToLowerInvariant() -match $imageExt -and $_.FullName -notmatch '\\backgrounds\\' -and $_.Name -notmatch '^preview\.' })
            foreach ($s in $stray) { Fail "${n}: image outside backgrounds/ (other than the preview): $($s.Name)" }
        }
        { $_ -in 'bundled', 'config-only' } {
            $dir = if ($t.tier -eq 'bundled') { $bundledDir } else { $configDir }
            $other = if ($t.tier -eq 'bundled') { $configDir } else { $bundledDir }
            if (Test-Path $other) { Fail "${n}: has a folder in the wrong tier" }
            if (-not (Test-Path $dir)) { Fail "${n}: folder missing; run tools/theme/sync-themes.ps1"; break }
            if ($configAllow -notcontains $t.configLicense) { Fail "${n}: configuration licence '$($t.configLicense)' is not on the allowlist" }
            if (-not $t.attribution) { Fail "${n}: attribution is required" }
            $licenceFiles = @(Get-ChildItem -LiteralPath $dir -File | Where-Object { $_.Name -match '^(license|licence|copying)' })
            if ($licenceFiles.Count -eq 0) { Fail "${n}: no author licence file (LICENSE/COPYING) in the folder" }
            if (-not ((Test-Path (Join-Path $dir 'colors.toml')) -or (Test-Path (Join-Path $dir 'alacritty.toml')))) {
                Fail "${n}: no palette (colors.toml or alacritty.toml)"
            }
            $metaPath = Join-Path $dir 'theme.json'
            if (-not (Test-Path $metaPath)) { Fail "${n}: theme.json missing" }
            else {
                $meta = Get-Content -Raw -Encoding UTF8 $metaPath | ConvertFrom-Json
                if ($meta.commit -ne $t.commit -or $meta.tier -ne $t.tier) { Fail "${n}: theme.json is stale; run tools/theme/sync-themes.ps1 -Only $n" }
            }
            $images = @(Get-ChildItem -LiteralPath $dir -Recurse -File | Where-Object { $_.Extension.ToLowerInvariant() -match $imageExt })
            if ($t.tier -eq 'bundled') {
                if ($backgroundAllow -notcontains $t.backgroundsLicense) {
                    Fail "${n}: wallpaper licence '$($t.backgroundsLicense)' is not on the allowlist (NC/ND licences never are)"
                }
                $stray = @($images | Where-Object { $_.FullName -notmatch '\\backgrounds\\' })
                foreach ($s in $stray) { Fail "${n}: image outside backgrounds/: $($s.Name)" }
            } else {
                if ($t.backgroundsLicense) { Fail "${n}: a wallpaper licence is set, so it should be bundled, not config-only" }
                foreach ($i in $images) { Fail "${n}: config-only theme contains an image: $($i.Name)" }
            }
        }
        default { Fail "${n}: unknown tier '$($t.tier)'" }
    }
}

foreach ($tier in 'bundled', 'config-only', 'nerdium') {
    $d = Join-Path $themesDir $tier
    if (-not (Test-Path $d)) { continue }
    foreach ($folder in Get-ChildItem -LiteralPath $d -Directory) {
        $entry = $sources | Where-Object { $_.name -eq $folder.Name }
        if (-not $entry -or $entry.tier -ne $tier) { Fail "themes/$tier/$($folder.Name): not listed as $tier in sources.json" }
    }
}

if ($errors.Count -gt 0) {
    $errors | ForEach-Object { Write-Host "FAIL $_" }
    Write-Host "$($errors.Count) problem(s)."
    exit 1
}
$counts = $sources | Group-Object tier | ForEach-Object { "$($_.Count) $($_.Name)" }
Write-Host "Theme policy OK: $($counts -join ', ')."
