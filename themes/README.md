# The Nerdium theme library

Every theme here comes from the Omarchy community, except the ones made for Nerdium itself in
[`nerdium/`](nerdium). [`sources.json`](sources.json) lists them all
with the commit they are pinned to, their licences and the evidence for those licences;
[`../tools/theme/sync-themes.ps1`](../tools/theme/sync-themes.ps1) builds the folders from it and
[`../tools/theme/check-themes.ps1`](../tools/theme/check-themes.ps1) enforces the rules below in CI.
Credits: [CREDITS.md](CREDITS.md).

## The rule: only bundle what we may redistribute

A theme is two things with possibly different owners: its **configuration** (colours, shell
settings, written by the theme author) and its **wallpapers** (often made by someone else). A
licence on a theme repository only covers what its author owns, so wallpapers are judged on their
own evidence.

| Tier | Folder | Requirement | Install |
| --- | --- | --- | --- |
| `nerdium` | `nerdium/<name>/` | made for Nerdium in this repository: configuration and wallpapers under an allowed licence (the folder's `LICENSE`), no commit to pin | copied from the library |
| `bundled` | `bundled/<name>/` | configuration **and every wallpaper** under an allowed licence, with written evidence (a NOTICE, CREDITS or README statement that the art is the author's own or under a named licence) | copied from the library |
| `config-only` | `config-only/<name>/` | configuration under an allowed licence; wallpapers not proven redistributable, so **no images in the folder** | wallpapers downloaded from the author's repository at the pinned commit |
| `catalog` | none | no licence (all rights reserved), or terms we cannot meet | the whole theme downloaded from the author's repository at the pinned commit |

Downloading on the user's machine from the author's own public repository is not redistribution by
Nerdium; it is the same thing `omarchy theme install` does.

### Allowed licences

- **Configuration**: MIT, 0BSD, ISC, BSD-2/3-Clause, Apache-2.0, Unlicense, CC0-1.0, MPL-2.0,
  GPL-2.0/3.0, LGPL-2.1/3.0. GPL and LGPL theme files stay in their own folder under their own
  licence (aggregation: they do not change Nerdium' licence).
- **Wallpapers**: MIT, 0BSD, ISC, BSD, Apache-2.0, Unlicense, CC0-1.0, CC-BY-3.0/4.0,
  CC-BY-SA-3.0/4.0, GPL. **Never NonCommercial (NC) or NoDerivatives (ND)**: Nerdium must stay
  freely redistributable, commercially too.
- **Not enough**: a licence badge without a licence file, "found on the internet", a wallpaper site,
  an unnamed photo, fan art of a film or game, a logo or trademark (including Omarchy's logo).

### What a bundled folder keeps

The author's licence, notice and credit files unchanged, the palette and shell files, `backgrounds/`
(bundled tier only) and a generated `theme.json` with the source repository, commit, licences and
attribution. Previews, screenshots, videos, scripts and source art are left out.

## Adding a theme

1. Read the theme's `LICENSE`, `NOTICE`/`CREDITS`/`THIRD_PARTY_NOTICES` and README. Decide the tier
   from the evidence, not the badge.
2. Add an entry to `sources.json`: `name` (lower-case, dashes), `title`, `tier`, `repo`, the full
   40-character `commit`, `stars`, `configLicense` and `backgroundsLicense` as SPDX ids (null when
   unknown), `evidence` (quote where the licence statement is) and `attribution`.
3. Run `tools\theme\sync-themes.ps1 -Only <name>`, then `tools\theme\check-themes.ps1`.
4. Try it: `tools\theme\waku-theme.ps1 install <name> -NoSet`, then `set <name>`.

To update a theme, change its `commit`, re-check its licence files at that commit, and sync again.
If an author asks for their theme to be removed or moved to the catalog, do it.
