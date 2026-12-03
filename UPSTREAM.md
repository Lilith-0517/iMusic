# Upstream provenance

This repository is a personal-use working copy of **Kumone** by missuo,
seeded from upstream commit
[`2e10324a093362c134df693d46f5196bc2b5f60d`](https://github.com/missuo/kumone/commit/2e10324a093362c134df693d46f5196bc2b5f60d)
(2026-11-22, the v0.3.38 changelog commit) of
https://github.com/missuo/kumone — licensed under LGPL-3.0 (see `LICENSE`
and `COPYING`).

It was seeded file-by-file through the Muse GitHub connector (a real
`fork` was not available to the connector), so there is no fork link and
no shared git history with upstream; syncing upstream changes is a manual
re-import for now.

## Workflow files not stored in this repo

The connector's GitHub App lacks the *Workflows* permission, so it cannot
create or update anything under `.github/workflows/`. Missing here:

- upstream's `ci.yml`, `release.yml`, and `build-cache.yml` (not needed
  for this project), and
- this project's own `.github/workflows/build-ipa.yml` (the unsigned IPA
  build) — it has to be added once through the GitHub web UI; its content
  is maintained alongside this seed.

## Binary files not stored in this repo

The connector can only push UTF-8 text, so the following 13 binary files
from the upstream tree are **not** stored here. The
`.github/workflows/build-ipa.yml` workflow fetches them from the pinned
upstream commit above at build time, so builds see the complete tree:

- `AppIcon.icon/Assets/Background.png`
- `AppIcon.icon/Assets/Mark.png`
- `Tests/KumoneCoreTests/Fixtures/offline.flac`
- `Tests/KumoneCoreTests/Fixtures/offline.m4a`
- `Tests/KumoneCoreTests/Fixtures/offline.mp3`
- `docs/icon.png`
- `docs/releases/0.3.37-comment-share.png`
- `docs/releases/0.3.37-macos-comments.png`
- `docs/screenshot-daily.png`
- `docs/screenshot-home.png`
- `docs/screenshot-lyrics.png`
- `docs/screenshot-nowplaying.png`
- `ios/KumoneIOS/Assets.xcassets/AppIcon.appiconset/AppIcon.png`
