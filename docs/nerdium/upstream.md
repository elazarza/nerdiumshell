# Staying in step with waku and Quickshell

## waku (daily merge)

[`.github/workflows/fork-sync.yml`](../../.github/workflows/fork-sync.yml) merges
`JanDeDobbeleer/waku` `main` into `main` every day. A clean merge is pushed; a conflict opens or
updates an issue labelled `upstream-sync` with the files to resolve:

```powershell
git fetch upstream; git merge upstream/main   # resolve, test, push
```

Files Nerdium rewrites for itself keep the Nerdium version in every merge (`merge=ours` in
[`.gitattributes`](../../.gitattributes)): `README.md` and the Claude plugin manifests.

`GITHUB_TOKEN` may not push commits that change `.github/workflows`, and waku changes its workflows
often. Add a **`SYNC_TOKEN`** repository secret: a fine-grained personal access token for this
repository with *Contents* and *Workflows* read/write.

waku's own `release`, `wiki`, `issue-analysis`, `issue-implement` and `dependabot` workflows need
waku's accounts and secrets; they are disabled in this repository (Actions tab).

## Quickshell (daily watch)

[`.github/workflows/quickshell-watch.yml`](../../.github/workflows/quickshell-watch.yml) compares
Quickshell's `master` with the commit in `.github/quickshell-upstream.txt` every day. New commits
open an issue labelled `quickshell-sync` listing them, the modules they touch and every change to the
QML API. With an **`ANTHROPIC_API_KEY`** secret, Claude also attempts the port and opens a draft
pull request, which `build.yml` builds and tests.

## No Quickshell code, ever

Quickshell is LGPL-3.0; Nerdium is MIT. Nerdium implements Quickshell's **API** (the names of types,
properties, signals and enums, and their documented behaviour) with its own code. Copying or
translating Quickshell's source would put that code under the LGPL. So, for people and agents:

- Read Quickshell's headers and docs to learn **what** a type does; write **how** from scratch on
  waku's services and the Windows APIs.
- Do not copy, paste, translate or closely paraphrase Quickshell function bodies, comments or tests.
- Enum values may match Quickshell's (they are part of the API).

The automatic port prompt in `quickshell-watch.yml` states the same rule.
