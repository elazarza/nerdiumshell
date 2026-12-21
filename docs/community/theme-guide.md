# Making a theme for Nerdium

A Nerdium theme is an [Omarchy](https://omarchy.org/) theme: the same repository works on Windows
with Nerdium and on Linux with Omarchy. Make one in ten minutes, share it with a GitHub topic, and
it can join the built-in library.

## 1. Start from the template

```powershell
nerdium theme new my-theme
cd my-theme
```

| File | What it sets | Needed |
| --- | --- | --- |
| `colors.toml` | the palette: surfaces, text, accent, warning colours | yes |
| `shell.bar.toml` | the bar: background, transparency, text, pill height | no |
| `shell.popups.toml` | popups: background, border | no |
| `backgrounds/` | wallpapers, used in name order (the first is the default) | no |
| `README.md`, `LICENSE` | what it is, wallpaper credits, your licence | yes, to be shared |
| `waku/theme.qml` | a full Nerdium `ThemeSpec`, used instead of the generated one | no (advanced) |

### colors.toml

The keys Nerdium reads: `accent` (the focused desktop, selections, the Start mark), `background`,
`lighter_background` (the bar's tint), `foreground` (text), `selection`, `muted`, `red` (errors,
low battery), `green` (charging), `yellow` (cautions), and the first colour of
`hyprland_active_border` (popup borders). The rest (`blue`, `magenta`, the `bright_*` colours) are
for Omarchy's terminals and apps; fill them in too so the theme works there.

Tips:

- Check contrast: text on `background` and `lighter_background` should read at a glance.
- The bar sits over the wallpaper; `background-alpha` in `shell.bar.toml` below about 0.7 needs a
  calm wallpaper behind it.
- Take the accent from the wallpaper so the desktop reads as one piece.

## 2. Try it

```powershell
nerdium theme install C:\path\to\my-theme
```

After a change: `nerdium theme remove my-theme`, then install again. `nerdium theme set <another>`
and back shows the difference. Your bar keeps its layout; only colours, font sizes and the wallpaper
change.

## 3. Wallpapers and licences

Your theme can only be **bundled** with Nerdium if we may share every file in it:

- Put a `LICENSE` file in the repository (MIT is the usual choice; a badge alone is not a licence).
- Use wallpapers you made, or ones under a licence that allows sharing: CC0, CC BY, CC BY-SA, MIT.
  Not NonCommercial (NC) or NoDerivatives (ND), not images from wallpaper sites or search results,
  not film, game or brand art, not the Omarchy logo.
- Credit every wallpaper in the README: file, author, source, licence. AI-generated art you made
  counts as yours; say so.

Themes without that still work with Nerdium (users download them from you); they just do not ship
inside it. The full policy: [themes/README.md](../../themes/README.md).

## 4. Share it

1. Push it to GitHub. Name the repository `omarchy-<name>-theme`, the convention both projects use.
2. Add the topics **`nerdium-theme`** and **`omarchy-theme`** (repository page → the gear next to
   *About*). Everyone finds it with `nerdium theme search`.
3. Add a `preview.png` (a screenshot of your desktop with the theme) and show it off in
   [Discussions → Show and tell](https://github.com/elazarza/nerdiumshell/discussions/categories/show-and-tell).
4. Want it in the built-in library? Open a
   [theme submission](https://github.com/elazarza/nerdiumshell/issues/new?template=theme-submission.yml).
   A maintainer checks the licences, decides the tier and adds it to `themes/sources.json`.

## Going further

### Glass for the bar and the dock

A theme can make the bar and the floating dock of cut glass instead of a flat colour:
`nerdium/material.json` in the theme folder (Omarchy ignores it). The glass has panes cut on a
slant like the NerdiumShell mark, a sheen and a gold rim; when the cursor comes onto the bar or the
dock, a band of light sweeps across and breaks into colour at the edge. [Aurum Prism](../../themes/nerdium/aurum-prism) uses it; its README lists the keys.

```json
{ "style": "prism", "body": ["#a8700f", "#5a3507", "#24140a"], "bodyAlpha": 0.72,
  "facets": ["#fff4d1", "#ffd36e", "#f0a92c"], "shimmerEvery": 9 }
```

The other material, `"style": "aurora"`, is frosted ice with two veils of aurora drifting through it
that flare up under the cursor. [Aurora Veil](../../themes/nerdium/aurora-veil) uses it; its README
lists the keys.

```json
{ "style": "aurora", "body": ["#0e2338", "#081627", "#040a14"], "bodyAlpha": 0.8,
  "aurora": ["#3dffb0", "#2ee6d6", "#7a6bff", "#ff5fd2"], "frost": "#d6f3ff", "rim": "#8fe9ff" }
```

### A full ThemeSpec

A theme can ship `waku/theme.qml`: a complete Nerdium `ThemeSpec` (fonts, radii, islands, fills)
that Nerdium uses as is instead of generating one from `colors.toml`. The properties are listed in
`src/host/qml/theme.h` and [docs/nerdium/themes.md](../nerdium/themes.md). Bar layouts are not part
of a theme: share those as a config (a `shell.qml` and its `widgets/`) instead.
