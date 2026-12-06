# The Nerdium community

Nerdium is built in the open, and its themes come from the people who use it.

## Where things happen

| Place | For |
| --- | --- |
| [Discussions → Show and tell](https://github.com/elazarza/nerdiumshell/discussions/categories/show-and-tell) | your desktop, your theme, your bar config |
| [Discussions → Q&A](https://github.com/elazarza/nerdiumshell/discussions/categories/q-a) | help with installing, themes and `shell.qml` |
| [Discussions → Ideas](https://github.com/elazarza/nerdiumshell/discussions/categories/ideas) | features you would like |
| [Issues](https://github.com/elazarza/nerdiumshell/issues/new/choose) | bugs, and theme submissions for the library |
| GitHub topic [`nerdium-theme`](https://github.com/topics/nerdium-theme) | every shared theme; `nerdium theme search` reads it |

## Ways to take part

- **Make a theme.** `nerdium theme new my-theme`, then follow the
  [theme guide](theme-guide.md). Tag the repository `nerdium-theme` and it shows up in
  `nerdium theme search`.
- **Get a theme into the library.** Submit it with the theme submission form. Themes whose
  configuration and wallpapers are all shareable are bundled; others can be listed so users download
  them from you ([the policy](../../themes/README.md)).
- **Share a bar.** Post your `shell.qml` and `widgets/` in Show and tell, with a screenshot.
- **Port a Quickshell shell.** Shells written for Quickshell run on Nerdium with few changes
  ([docs/shells.md](../shells.md)); the `waku-shell` skill does most of the work.
- **Fix and build.** See [CONTRIBUTING.md](../../CONTRIBUTING.md).

## Theme review

A maintainer reviewing a submitted theme checks:

1. A `LICENSE` file, and its licence is on the allowlist for configuration.
2. Every wallpaper's source and licence, from the README, NOTICE or CREDITS (not from a badge).
3. `colors.toml` (or `alacritty.toml`) loads: `nerdium theme install <repo>` then `set`.
4. Readable text on the bar and in popups.
5. The tier, then an entry in `themes/sources.json`, `tools/theme/sync-themes.ps1 -Only <name>`
   and `tools/theme/check-themes.ps1`.

Authors can ask for their theme to be removed or updated at any time; we do it.

Everyone here follows the [code of conduct](../../CODE_OF_CONDUCT.md).
