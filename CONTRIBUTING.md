# Contributing to Nerdium

Thanks for helping. Nerdium (NerdiumShell) is a fork of [waku](https://github.com/JanDeDobbeleer/waku);
most code changes follow waku's rules in [AGENTS.md](AGENTS.md), which apply to people and agents
alike.

## Themes

The easiest way to contribute: make a theme ([guide](docs/community/theme-guide.md)) and submit it
for the library with the
[theme submission form](https://github.com/elazarza/nerdiumshell/issues/new?template=theme-submission.yml).
Changes to `themes/` must pass `tools/theme/check-themes.ps1` ([policy](themes/README.md)).

## Bugs and ideas

- Bug: [open an issue](https://github.com/elazarza/nerdiumshell/issues/new?template=bug-report.yml)
  with `nerdium doctor` and `nerdium status` output.
- Idea or question: [Discussions](https://github.com/elazarza/nerdiumshell/discussions).

## Code

1. Set up the toolchain and build: [docs/nerdium/development.md](docs/nerdium/development.md).
2. Branch from `main`; keep a change to one topic.
3. Run what covers your change: the build, `ctest`, the `all_qmllint` target (the warning count must
   not rise) and, for scripts, `tools/theme/check-themes.ps1`. Format C++ with `clang-format -i`.
4. Open a pull request saying what changed, why, and how you tested it.

Engine changes that are not Nerdium-specific are better sent to
[waku](https://github.com/JanDeDobbeleer/waku) first: Nerdium merges waku every day, so they reach
Nerdium too, and everyone benefits.

## Two rules that keep Nerdium shareable

- **No Quickshell source code.** Quickshell is LGPL-3.0; Nerdium is MIT. Implement Quickshell's API
  from its documentation, never by copying or translating its code
  ([docs/nerdium/upstream.md](docs/nerdium/upstream.md)).
- **Only bundle what may be shared.** Wallpapers and other assets need a licence that allows it
  ([themes/README.md](themes/README.md)).

By contributing you agree your contribution is MIT licensed, like the rest of Nerdium, and that you
follow the [code of conduct](CODE_OF_CONDUCT.md).
